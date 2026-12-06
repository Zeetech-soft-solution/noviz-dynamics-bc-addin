namespace Zeetech.NovizAI;

using System.Reflection;

/// <summary>
/// The form of a create or update the AI prepared (the relay's forms service),
/// built from Business Central's own page for the record: its card or document
/// page (Page Metadata, the one whose view matches the record's document type)
/// and that page's fields in its order (Page Control Field), with Business
/// Central's captions, types and choices. The values are Business Central's
/// own: a dry run inserts the record as a user would (number series, defaults,
/// the customer's or vendor's details, the lines' prices), reads the form, and
/// is then rolled back, so nothing is saved and no number is used.
///   form_definition {doctype, name?, filters, values} -> {doctype, name?, title?, sections}
/// Run with Codeunit.Run; it always ends in an error that rolls the dry run
/// back: the form when that error is DryRunDone, else Business Central's own
/// refusal.
/// </summary>
codeunit 73725089 "NVZ Noviz AI Form Reader"
{
    Access = Internal;

    var
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        DocumentLines: Codeunit "NVZ Noviz AI Document Lines";
        Spec: JsonObject;
        Definition: JsonObject;
        DryRunDoneTok: Label 'NVZ form read', Locked = true;
        NoInsertPermissionErr: Label 'You do not have permission to create %1.', Comment = '%1 = table caption';
        NoModifyPermissionErr: Label 'You do not have permission to change %1.', Comment = '%1 = table caption';
        TrueTok: Label 'true', Locked = true;
        FalseTok: Label 'false', Locked = true;
        LinesTok: Label 'Lines', Locked = true;
        ReadFieldsTok: Label 'Type,No.,Description,Quantity,Unit of Measure Code,Unit Price,Direct Unit Cost,Line Discount %,Line Amount,Location Code', Locked = true;
        TitleTok: Label '%1 %2', Locked = true, Comment = '%1 = page caption, %2 = record number';

    trigger OnRun()
    var
        RecRef: RecordRef;
        Values: JsonObject;
        Saved: JsonObject;
        Existing: Boolean;
    begin
        RecRef.Open(Helper.ResolveTable(Executor.GetText(Spec, 'doctype')));
        Values := GetValues();
        Existing := Executor.GetText(Spec, 'name') <> '';
        if Existing then begin
            if not RecRef.WritePermission() then
                Error(NoModifyPermissionErr, RecRef.Caption());
            Executor.FindByName(RecRef, Spec);
            Saved := Helper.RecordToJson(RecRef, HeaderFieldNames(RecRef));
            ValidateHeader(RecRef, Values, false);
        end else begin
            if not RecRef.WritePermission() then
                Error(NoInsertPermissionErr, RecRef.Caption());
            RecRef.Init();
            SetFixedValues(RecRef);
            RecRef.Insert(true);
            ValidateHeader(RecRef, Values, true);
            RecRef.Modify(true);
            DocumentLines.InsertLines(RecRef, Values);
        end;
        Definition := Build(RecRef, Existing, Saved);
        // Everything above is rolled back by this error: the dry run leaves nothing behind.
        Error(DryRunDoneTok);
    end;

    procedure SetSpec(NewSpec: JsonObject)
    begin
        Spec := NewSpec;
        Clear(Definition);
    end;

    /// <summary>The form, when the run ended with the dry run's own error.</summary>
    procedure GetDefinition(var Result: JsonObject): Boolean
    begin
        if GetLastErrorText() <> DryRunDoneTok then
            exit(false);
        Result := Definition;
        exit(true);
    end;

    local procedure Build(var RecRef: RecordRef; Existing: Boolean; Saved: JsonObject) Result: JsonObject
    var
        Sections: JsonArray;
        Section: JsonObject;
        Columns: JsonArray;
        Fields: JsonArray;
        PageCaption: Text;
        PageNo: Integer;
    begin
        PageNo := FormPage(RecRef, PageCaption);
        if PageCaption = '' then
            PageCaption := RecRef.Caption();
        Fields := PageFields(RecRef, PageNo, Existing, Saved);
        Columns.Add(Fields);
        Section.Add('label', '');
        Section.Add('columns', Columns);
        Sections.Add(Section);
        if DocumentLines.LinesTableName(RecRef) <> '' then
            Sections.Add(LinesSection(RecRef));
        Result.Add('doctype', PageCaption);
        Result.Add('sections', Sections);
        if Existing then begin
            Result.Add('name', Format(RecRef.Field(Helper.RecordNameFieldNo(RecRef)).Value()));
            Result.Add('title', StrSubstNo(TitleTok, PageCaption, Format(RecRef.Field(Helper.RecordNameFieldNo(RecRef)).Value())));
        end;
    end;

    /// <summary>The record's card or document page: the one whose view names the record's fixed values (its document type), else the first.</summary>
    local procedure FormPage(var RecRef: RecordRef; var PageCaption: Text): Integer
    var
        PageMeta: Record "Page Metadata";
        Fixed: List of [Text];
        Value: Text;
        Fallback: Integer;
        FallbackCaption: Text;
        Matches: Boolean;
    begin
        Fallback := 0;
        FixedValues(Fixed);
        PageMeta.SetRange(SourceTable, RecRef.Number());
        PageMeta.SetFilter(PageType, '%1|%2', PageMeta.PageType::Card, PageMeta.PageType::Document);
        PageMeta.SetRange(APIPublisher, '');
        if PageMeta.FindSet() then
            repeat
                if Fallback = 0 then begin
                    Fallback := PageMeta.ID;
                    FallbackCaption := PageMeta.Caption;
                end;
                Matches := Fixed.Count() > 0;
                foreach Value in Fixed do
                    if StrPos(PageMeta.SourceTableView, 'FILTER(' + Value + ')') = 0 then
                        Matches := false;
                if Matches then begin
                    PageCaption := PageMeta.Caption;
                    exit(PageMeta.ID);
                end;
            until PageMeta.Next() = 0;
        PageCaption := FallbackCaption;
        exit(Fallback);
    end;

    /// <summary>The page's fields in its order: those it always shows; read-only where the page or Business Central keeps them.</summary>
    local procedure PageFields(var RecRef: RecordRef; PageNo: Integer; Existing: Boolean; Saved: JsonObject) Fields: JsonArray
    var
        PageField: Record "Page Control Field";
        Seen: List of [Integer];
        Field: JsonObject;
    begin
        if PageNo = 0 then
            exit;
        PageField.SetRange(PageNo, PageNo);
        PageField.SetRange(TableNo, RecRef.Number());
        PageField.SetFilter(FieldNo, '<>0');
        if PageField.FindSet() then
            repeat
                if (not Seen.Contains(PageField.FieldNo)) and AlwaysShown(PageField.Visible) then
                    if FieldDefinition(RecRef, PageField.FieldNo, LowerCase(PageField.Editable) = FalseTok, Existing, Saved, Field) then begin
                        Seen.Add(PageField.FieldNo);
                        Fields.Add(Field);
                    end;
            until PageField.Next() = 0;
    end;

    local procedure AlwaysShown(Visible: Text): Boolean
    begin
        exit((Visible = '') or (LowerCase(Visible) = TrueTok));
    end;

    local procedure FieldDefinition(var RecRef: RecordRef; FieldNo: Integer; PageReadOnly: Boolean; Existing: Boolean; Saved: JsonObject; var Field: JsonObject): Boolean
    var
        FieldMeta: Record Field;
        FldRef: FieldRef;
        Row: JsonObject;
        Names: JsonArray;
        Tok: JsonToken;
        SavedTok: JsonToken;
        FieldType: Text;
        ReadOnly: Boolean;
    begin
        Clear(Field);
        if not FieldMeta.Get(RecRef.Number(), FieldNo) then
            exit(false);
        if FieldMeta.ObsoleteState = FieldMeta.ObsoleteState::Removed then
            exit(false);
        FldRef := RecRef.Field(FieldNo);
        FieldType := FormType(FldRef, FieldMeta.RelationTableNo <> 0);
        if FieldType = '' then
            exit(false);
        Field.Add('fieldname', FldRef.Name());
        Field.Add('label', FldRef.Caption());
        Field.Add('fieldtype', FieldType);
        if FieldType = 'Select' then
            Field.Add('options', Choices(FldRef))
        else
            if FieldType = 'Link' then
                Field.Add('options', TableCaption(FieldMeta.RelationTableNo));
        // The record's number and its fixed values (its document type) belong to Business Central.
        ReadOnly := PageReadOnly or (FldRef.Class <> FieldClass::Normal) or IsPrimaryKey(RecRef, FieldNo) or IsFixed(FldRef.Name());
        if ReadOnly then
            Field.Add('read_only', true);
        Names.Add(FldRef.Name());
        Row := Helper.RecordToJson(RecRef, Names);
        if (not Existing) and IsPrimaryKey(RecRef, FieldNo) and (not IsFixed(FldRef.Name())) then
            // A new record's number is given by its number series on save; the dry run's is not kept.
            Field.Add('value', '')
        else
            if Row.Get(FldRef.Name(), Tok) then
                Field.Add('value', Tok)
            else
                Field.Add('value', '');
        if Existing and Saved.Get(FldRef.Name(), SavedTok) then
            if Row.Get(FldRef.Name(), Tok) then
                if Helper.TokenText(SavedTok) <> Helper.TokenText(Tok) then
                    Field.Add('saved', SavedTok);
        exit(true);
    end;

    /// <summary>The shared field type names the forms service lays out.</summary>
    local procedure FormType(var FldRef: FieldRef; Related: Boolean): Text
    begin
        case FldRef.Type of
            FieldType::Code, FieldType::Text:
                if Related then
                    exit('Link')
                else
                    exit('Data');
            FieldType::Integer, FieldType::BigInteger:
                exit('Int');
            FieldType::Decimal:
                exit('Float');
            FieldType::Date:
                exit('Date');
            FieldType::DateTime:
                exit('Datetime');
            FieldType::Time:
                exit('Time');
            FieldType::Boolean:
                exit('Check');
            FieldType::Option:
                exit('Select');
        end;
        exit('');
    end;

    /// <summary>An option's or enum's choices as lists show them (their captions).</summary>
    local procedure Choices(var FldRef: FieldRef) Result: JsonArray
    var
        Captions: List of [Text];
        Caption: Text;
    begin
        Captions := FldRef.OptionCaption().Split(',');
        foreach Caption in Captions do
            Result.Add(Caption);
    end;

    local procedure TableCaption(TableNo: Integer): Text
    var
        AllObj: Record AllObjWithCaption;
    begin
        if AllObj.Get(AllObj."Object Type"::Table, TableNo) then
            exit(AllObj."Object Caption");
        exit('');
    end;

    /// <summary>The lines as a table: the columns the extension reads and writes for a document's lines.</summary>
    local procedure LinesSection(var HeaderRef: RecordRef) Section: JsonObject
    var
        FieldMeta: Record Field;
        LineRef: RecordRef;
        LineField: FieldRef;
        Table: JsonObject;
        Columns: JsonArray;
        ColumnNames: JsonArray;
        Rows: JsonArray;
        Row: JsonObject;
        Column: JsonObject;
        SectionColumns: JsonArray;
        Fields: JsonArray;
        FieldName: Text;
        FieldNo: Integer;
    begin
        LineRef.Open(Helper.ResolveTable(DocumentLines.LinesTableName(HeaderRef)));
        foreach FieldName in ReadFieldsTok.Split(',') do
            if TryResolve(LineRef, FieldName, FieldNo) then
                if FieldMeta.Get(LineRef.Number(), FieldNo) then begin
                    Clear(Column);
                    Column.Add('fieldname', LineRef.Field(FieldNo).Name());
                    Column.Add('label', LineRef.Field(FieldNo).Caption());
                    LineField := LineRef.Field(FieldNo);
                    Column.Add('fieldtype', FormType(LineField, FieldMeta.RelationTableNo <> 0));
                    if LineRef.Field(FieldNo).Type = FieldType::Option then
                        Column.Add('options', ChoicesOf(LineRef, FieldNo));
                    if LineRef.Field(FieldNo).Class <> FieldClass::Normal then
                        Column.Add('read_only', true);
                    Columns.Add(Column);
                    ColumnNames.Add(LineRef.Field(FieldNo).Name());
                end;
        DocumentLines.FilterLinesOf(HeaderRef, LineRef);
        if LineRef.FindSet() then
            repeat
                Row := Helper.RecordToJson(LineRef, ColumnNames);
                Row.Add('name', Format(LineRef.Field(Helper.RecordNameFieldNo(LineRef)).Value()));
                Rows.Add(Row);
            until LineRef.Next() = 0;
        Table.Add('fieldname', DocumentLines.LinesTableName(HeaderRef));
        Table.Add('label', LinesTok);
        Table.Add('fieldtype', 'Table');
        Table.Add('columns', Columns);
        Table.Add('rows', Rows);
        Fields.Add(Table);
        SectionColumns.Add(Fields);
        Section.Add('label', LinesTok);
        Section.Add('columns', SectionColumns);
    end;

    local procedure ChoicesOf(var LineRef: RecordRef; FieldNo: Integer): JsonArray
    var
        FldRef: FieldRef;
    begin
        FldRef := LineRef.Field(FieldNo);
        exit(Choices(FldRef));
    end;

    [TryFunction]
    local procedure TryResolve(var RecRef: RecordRef; FieldName: Text; var FieldNo: Integer)
    begin
        FieldNo := Helper.ResolveField(RecRef, FieldName);
    end;

    local procedure HeaderFieldNames(var RecRef: RecordRef) Names: JsonArray
    var
        Idx: Integer;
    begin
        for Idx := 1 to RecRef.FieldCount() do
            if RecRef.FieldIndex(Idx).Class = FieldClass::Normal then
                Names.Add(RecRef.FieldIndex(Idx).Name());
    end;

    /// <summary>The prepared header values, as a user enters them (each validated); a record's number only on a new one.</summary>
    local procedure ValidateHeader(var RecRef: RecordRef; Values: JsonObject; New: Boolean)
    var
        FldRef: FieldRef;
        ValueTok: JsonToken;
        FieldName: Text;
        FieldNo: Integer;
    begin
        foreach FieldName in Values.Keys() do begin
            Values.Get(FieldName, ValueTok);
            if not (ValueTok.IsArray() or ValueTok.IsObject()) then begin
                FieldNo := Helper.ResolveField(RecRef, FieldName);
                if not (New and IsPrimaryKey(RecRef, FieldNo)) and not IsFixed(FieldName) then begin
                    FldRef := RecRef.Field(FieldNo);
                    Helper.ValidateFromJson(FldRef, ValueTok);
                end;
            end;
        end;
    end;

    local procedure SetFixedValues(var RecRef: RecordRef)
    var
        FldRef: FieldRef;
        Tok: JsonToken;
        Triple: JsonArray;
        FieldTok: JsonToken;
        OpTok: JsonToken;
        ValueTok: JsonToken;
    begin
        foreach Tok in Executor.GetArray(Spec, 'filters') do
            if Tok.IsArray() then begin
                Triple := Tok.AsArray();
                Triple.Get(0, FieldTok);
                Triple.Get(1, OpTok);
                Triple.Get(2, ValueTok);
                if OpTok.AsValue().AsText() = '=' then begin
                    FldRef := RecRef.Field(Helper.ResolveField(RecRef, FieldTok.AsValue().AsText()));
                    Helper.ValidateFromJson(FldRef, ValueTok);
                end;
            end;
    end;

    /// <summary>The values of the relay's "=" filters (a shared table's document type).</summary>
    local procedure FixedValues(var Fixed: List of [Text])
    var
        Tok: JsonToken;
        Triple: JsonArray;
        OpTok: JsonToken;
        ValueTok: JsonToken;
    begin
        foreach Tok in Executor.GetArray(Spec, 'filters') do
            if Tok.IsArray() then begin
                Triple := Tok.AsArray();
                Triple.Get(1, OpTok);
                Triple.Get(2, ValueTok);
                if OpTok.AsValue().AsText() = '=' then
                    Fixed.Add(Helper.TokenText(ValueTok));
            end;
    end;

    local procedure IsFixed(FieldName: Text): Boolean
    var
        Tok: JsonToken;
        Triple: JsonArray;
        FieldTok: JsonToken;
    begin
        foreach Tok in Executor.GetArray(Spec, 'filters') do
            if Tok.IsArray() then begin
                Triple := Tok.AsArray();
                Triple.Get(0, FieldTok);
                if Helper.TokenText(FieldTok) = FieldName then
                    exit(true);
            end;
        exit(false);
    end;

    local procedure IsPrimaryKey(var RecRef: RecordRef; FieldNo: Integer): Boolean
    var
        PKRef: KeyRef;
        Idx: Integer;
    begin
        PKRef := RecRef.KeyIndex(1);
        for Idx := 1 to PKRef.FieldCount() do
            if PKRef.FieldIndex(Idx).Number() = FieldNo then
                exit(true);
        exit(false);
    end;

    local procedure GetValues(): JsonObject
    var
        Tok: JsonToken;
        Empty: JsonObject;
    begin
        if Spec.Get('values', Tok) then
            if Tok.IsObject() then
                exit(Tok.AsObject());
        exit(Empty);
    end;
}
