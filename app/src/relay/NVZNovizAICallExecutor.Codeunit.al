namespace Zeetech.NovizAI;

/// <summary>
/// Runs one call spec from the relay inside Business Central and returns the
/// result as JSON, the same contract as the Noviz AI ERPNext plugin:
///   get_list   {doctype, fields, filters, order_by, limit, start}  -> array of rows
///   get_doc    {doctype, name, fields, filters}                    -> one row (with its lines, for a quote or order)
///   create_doc {doctype, values, filters}                          -> the created row
///   update_doc {doctype, name, values, filters}                    -> the updated row
///   get_actions {doctype, name, filters}                            -> what this user can do next (Noviz AI Doc Workflow)
///   run_action  {doctype, name, filters, action}                    -> runs one of them
///   get_activity / get_attachment {doctype, name, file}             -> a record's notes, activity and files (Noviz AI Doc Activity)
///   add_comment {doctype, name, values: {text}}                      -> a Note on the record
///   aggregate {doctype, filters, group_by, metrics, ...}            -> grouped figures (Noviz AI Aggregate)
///   batch {requests: [reads]}                                       -> {results: [each read's result or error]}
///   form_definition {doctype, name?, filters, values}               -> the record's form (Noviz AI Form Reader)
///   save_form {doctype, name?, filters, values}                     -> saves it as create_doc / update_doc do
/// "doctype" is a Business Central table name, field names are Business
/// Central field names. Any failure comes back as {"error": "..."} so the
/// agent can explain it instead of the chat breaking.
/// </summary>
codeunit 73725076 "NVZ Noviz AI Call Executor"
{
    Access = Internal;

    var
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        DocumentLines: Codeunit "NVZ Noviz AI Document Lines";
        LastDocument: RecordId;
        HasLastDocument: Boolean;
        UnsupportedKindErr: Label '"%1" is not available in Business Central.', Comment = '%1 = call kind';
        NotFoundErr: Label '%1 "%2" was not found.', Comment = '%1 = table caption, %2 = record id';
        MaxRowsTok: Label '500', Locked = true;
        ReadsOnlyErr: Label 'Only reads can run in a batch.';

    procedure Execute(Spec: JsonObject): JsonToken
    var
        WriteRunner: Codeunit "NVZ Noviz AI Write Runner";
        DocWorkflow: Codeunit "NVZ Noviz AI Doc Workflow";
        ReportRunner: Codeunit "NVZ Noviz AI Report Runner";
        DocActivity: Codeunit "NVZ Noviz AI Doc Activity";
        FormReader: Codeunit "NVZ Noviz AI Form Reader";
        Rows: JsonArray;
        Row: JsonObject;
        Kind: Text;
    begin
        Kind := GetText(Spec, 'kind');
        ClearLastError();
        case Kind of
            'get_list':
                if TryGetList(Spec, Rows) then
                    exit(Rows.AsToken());
            'get_doc':
                if TryGetDoc(Spec, Row) then
                    exit(Row.AsToken());
            'aggregate':
                if TryAggregate(Spec, Row) then
                    exit(Row.AsToken());
            'batch':
                exit(Batch(Spec).AsToken());
            'form_definition':
                begin
                    // A dry run in its own transaction, always rolled back (Noviz AI Form Reader).
                    Commit();
                    FormReader.SetSpec(Spec);
                    if not FormReader.Run() then
                        if FormReader.GetDefinition(Row) then
                            exit(Row.AsToken());
                end;
            'save_form':
                exit(Saved(Execute(AsWrite(Spec))));
            'get_actions':
                if TryGetActions(Spec, Row) then
                    exit(Row.AsToken());
            'get_activity':
                if TryGetActivity(Spec, Row) then
                    exit(Row.AsToken());
            'get_attachment':
                if TryGetAttachment(Spec, Row) then
                    exit(Row.AsToken());
            'add_comment':
                begin
                    // As a write: its own transaction, so a refused note rolls back.
                    Commit();
                    DocActivity.SetSpec(Spec);
                    if DocActivity.Run() then begin
                        Commit();
                        exit(DocActivity.GetResult().AsToken());
                    end;
                end;
            'run_report':
                begin
                    // A report runs in its own transaction, as a write does.
                    Commit();
                    ReportRunner.SetSpec(Spec);
                    if ReportRunner.Run() then
                        exit(ReportRunner.GetResult().AsToken());
                end;
            'run_action':
                begin
                    // As a write: its own transaction, so a refused action rolls back.
                    Commit();
                    DocWorkflow.SetSpec(Spec);
                    if DocWorkflow.Run() then begin
                        Commit();
                        exit(DocWorkflow.GetResult().AsToken());
                    end;
                end;
            'create_doc', 'update_doc':
                begin
                    // Writes run in their own transaction (Codeunit.Run), so a
                    // failed validation rolls back cleanly and is reported.
                    Commit();
                    WriteRunner.SetSpec(Spec);
                    if WriteRunner.Run() then begin
                        Commit();
                        RememberDocument(WriteRunner.GetRecordId());
                        exit(WriteRunner.GetResult().AsToken());
                    end;
                end;
            else
                exit(ErrorToken(StrSubstNo(UnsupportedKindErr, Kind)));
        end;
        exit(ErrorToken(GetLastErrorText()));
    end;

    [TryFunction]
    local procedure TryAggregate(Spec: JsonObject; var Answer: JsonObject)
    var
        Aggregate: Codeunit "NVZ Noviz AI Aggregate";
    begin
        Answer := Aggregate.Run(Spec);
    end;

    /// <summary>
    /// Several reads in one round trip (the relay's batch): each read runs as
    /// this user and gets its own result or its own error, in order. Never a write.
    /// </summary>
    local procedure Batch(Spec: JsonObject) Answer: JsonObject
    var
        Results: JsonArray;
        Item: JsonObject;
        Tok: JsonToken;
        Taken: Integer;
    begin
        Taken := 0;
        foreach Tok in GetArray(Spec, 'requests') do
            if Taken < MaxBatch() then begin
                Taken += 1;
                if Tok.IsObject() then
                    Item := Tok.AsObject()
                else
                    Clear(Item);
                if GetText(Item, 'kind') in ['get_list', 'get_doc', 'aggregate', 'get_actions', 'get_activity', 'get_attachment', 'form_definition'] then
                    Results.Add(Execute(Item))
                else
                    Results.Add(ErrorToken(ReadsOnlyErr));
            end;
        Answer.Add('results', Results);
    end;

    /// <summary>A form's save as the write it is: a new record is created, a record that exists is updated.</summary>
    local procedure AsWrite(Spec: JsonObject) Write: JsonObject
    var
        Tok: JsonToken;
    begin
        if GetText(Spec, 'name') = '' then
            Write.Add('kind', 'create_doc')
        else begin
            Write.Add('kind', 'update_doc');
            Write.Add('name', GetText(Spec, 'name'));
        end;
        Write.Add('doctype', GetText(Spec, 'doctype'));
        Write.Add('filters', GetArray(Spec, 'filters'));
        if Spec.Get('values', Tok) then
            Write.Add('values', Tok);
    end;

    /// <summary>A saved form's result names the record by its number ("name", the relay protocol's record id).</summary>
    local procedure Saved(Result: JsonToken): JsonToken
    var
        RecId: RecordId;
        RecRef: RecordRef;
        Answer: JsonObject;
    begin
        if not Result.IsObject() then
            exit(Result);
        Answer := Result.AsObject();
        if Answer.Contains('error') or Answer.Contains('name') or not GetLastDocument(RecId) then
            exit(Result);
        RecRef := RecId.GetRecord();
        Answer.Add('name', Format(RecRef.Field(Helper.RecordNameFieldNo(RecRef)).Value()));
        exit(Answer.AsToken());
    end;

    local procedure MaxBatch(): Integer
    begin
        exit(10);
    end;

    [TryFunction]
    local procedure TryGetList(Spec: JsonObject; var Rows: JsonArray)
    var
        FirstRecord: RecordId;
        RecRef: RecordRef;
        FieldNames: JsonArray;
        Limit: Integer;
        Start: Integer;
        Taken: Integer;
    begin
        Helper.OpenForRead(RecRef, GetText(Spec, 'doctype'));
        Helper.ApplySort(RecRef, GetText(Spec, 'order_by'));
        ApplyFilters(RecRef, Spec);
        FieldNames := GetArray(Spec, 'fields');
        Limit := GetInt(Spec, 'limit', 20);
        Start := GetInt(Spec, 'start', 0);
        if (Limit <= 0) or (Limit > MaxRows()) then
            Limit := MaxRows();
        if not RecRef.FindSet() then
            exit;
        if Start > 0 then
            if RecRef.Next(Start) < Start then
                exit;
        repeat
            Rows.Add(Helper.RecordToJson(RecRef, FieldNames));
            Taken += 1;
            // "The latest quote" is a one-row list: that record is what the answer is about.
            if Taken = 1 then
                FirstRecord := RecRef.RecordId();
        until (Taken >= Limit) or (RecRef.Next() = 0);
        if Taken = 1 then
            RememberDocument(FirstRecord);
    end;

    [TryFunction]
    local procedure TryGetActions(Spec: JsonObject; var Answer: JsonObject)
    var
        DocWorkflow: Codeunit "NVZ Noviz AI Doc Workflow";
    begin
        Answer := DocWorkflow.GetActions(Spec);
        RememberShown(Spec);
    end;

    /// <summary>
    /// The relay asks for the actions or the activity of the one record its card shows, also when
    /// that record came from a longer list or from the relay's cache. It names the shown record, so it
    /// wins over records read earlier in the question (a customer looked up before their quote).
    /// </summary>
    local procedure RememberShown(Spec: JsonObject)
    var
        RecRef: RecordRef;
    begin
        Helper.OpenForRead(RecRef, GetText(Spec, 'doctype'));
        FindByName(RecRef, Spec);
        RememberDocument(RecRef.RecordId());
    end;

    [TryFunction]
    local procedure TryGetActivity(Spec: JsonObject; var Answer: JsonObject)
    var
        DocActivity: Codeunit "NVZ Noviz AI Doc Activity";
    begin
        Answer := DocActivity.GetActivity(Spec);
        RememberShown(Spec);
    end;

    [TryFunction]
    local procedure TryGetAttachment(Spec: JsonObject; var Answer: JsonObject)
    var
        DocActivity: Codeunit "NVZ Noviz AI Doc Activity";
    begin
        Answer := DocActivity.GetAttachment(Spec);
    end;

    [TryFunction]
    local procedure TryGetDoc(Spec: JsonObject; var Row: JsonObject)
    var
        RecRef: RecordRef;
    begin
        Helper.OpenForRead(RecRef, GetText(Spec, 'doctype'));
        FindByName(RecRef, Spec);
        Row := Helper.RecordToJson(RecRef, GetArray(Spec, 'fields'));
        // A quote's or order's lines come with it (the relay's "items").
        DocumentLines.AddLinesToJson(RecRef, Row);
        RememberDocument(RecRef.RecordId());
    end;

    /// <summary>
    /// The record of the last get_doc, create_doc, update_doc or one-row get_list in this question:
    /// what a single-record answer is about, for its Download PDF and Open buttons.
    /// </summary>
    procedure GetLastDocument(var RecId: RecordId): Boolean
    begin
        RecId := LastDocument;
        exit(HasLastDocument);
    end;

    procedure ClearLastDocument()
    begin
        Clear(LastDocument);
        HasLastDocument := false;
    end;

    local procedure RememberDocument(RecId: RecordId)
    begin
        LastDocument := RecId;
        HasLastDocument := true;
    end;

    /// <summary>
    /// Finds one record: the spec's filters (e.g. a fixed "Document Type") plus
    /// the record id ("name") on the last primary-key field ("No.").
    /// </summary>
    procedure FindByName(var RecRef: RecordRef; Spec: JsonObject)
    var
        PKRef: KeyRef;
        Triple: JsonArray;
        Name: Text;
    begin
        ApplyFilters(RecRef, Spec);
        Name := GetText(Spec, 'name');
        PKRef := RecRef.KeyIndex(1);
        Triple.Add(PKRef.FieldIndex(PKRef.FieldCount()).Name());
        Triple.Add('=');
        Triple.Add(Name);
        Helper.ApplyFilter(RecRef, Triple);
        if not RecRef.FindFirst() then
            Error(NotFoundErr, RecRef.Caption(), Name);
    end;

    procedure ApplyFilters(var RecRef: RecordRef; Spec: JsonObject)
    var
        Tok: JsonToken;
    begin
        foreach Tok in GetArray(Spec, 'filters') do
            if Tok.IsArray() then
                Helper.ApplyFilter(RecRef, Tok.AsArray());
    end;

    local procedure ErrorToken(Message: Text): JsonToken
    var
        Obj: JsonObject;
    begin
        Obj.Add('error', Message);
        exit(Obj.AsToken());
    end;

    procedure GetText(Obj: JsonObject; KeyName: Text): Text
    var
        Tok: JsonToken;
    begin
        if not Obj.Get(KeyName, Tok) then
            exit('');
        exit(Helper.TokenText(Tok));
    end;

    procedure GetArray(Obj: JsonObject; KeyName: Text): JsonArray
    var
        Tok: JsonToken;
        Empty: JsonArray;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsArray() then
                exit(Tok.AsArray());
        exit(Empty);
    end;

    local procedure GetInt(Obj: JsonObject; KeyName: Text; DefaultValue: Integer): Integer
    var
        Tok: JsonToken;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsValue() then
                if not Tok.AsValue().IsNull() then
                    exit(Tok.AsValue().AsInteger());
        exit(DefaultValue);
    end;

    local procedure MaxRows(): Integer
    var
        Value: Integer;
    begin
        Evaluate(Value, MaxRowsTok);
        exit(Value);
    end;
}
