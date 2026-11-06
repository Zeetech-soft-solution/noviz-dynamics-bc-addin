namespace Zeetech.NovizAI;

/// <summary>
/// Creates or updates one record from a relay call spec. Run with
/// Codeunit.Run so the write is its own transaction: on any error (missing
/// field, failed validation, no permission) nothing is saved and the caller
/// gets the error text. Every field is set with Validate and the record is
/// inserted / modified with its triggers, exactly like a user doing it. A
/// quote's or order's lines are inserted after the header (Noviz AI Document Lines).
/// </summary>
codeunit 73725077 "NVZ Noviz AI Write Runner"
{
    Access = Internal;

    var
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        DocumentLines: Codeunit "NVZ Noviz AI Document Lines";
        ResultRecordId: RecordId;
        Spec: JsonObject;
        Result: JsonObject;
        NoInsertPermissionErr: Label 'You do not have permission to create %1.', Comment = '%1 = table caption';
        NoModifyPermissionErr: Label 'You do not have permission to change %1.', Comment = '%1 = table caption';
        LinesOnUpdateErr: Label 'Changing the lines of an existing %1 is not supported yet. Open it in Business Central to change its lines.', Comment = '%1 = table caption';

    trigger OnRun()
    begin
        if Executor.GetText(Spec, 'kind') = 'create_doc' then
            CreateRecord()
        else
            UpdateRecord();
    end;

    procedure SetSpec(NewSpec: JsonObject)
    begin
        Spec := NewSpec;
        Clear(Result);
    end;

    procedure GetResult(): JsonObject
    begin
        exit(Result);
    end;

    /// <summary>The record that was created or updated.</summary>
    procedure GetRecordId(): RecordId
    begin
        exit(ResultRecordId);
    end;

    local procedure CreateRecord()
    var
        RecRef: RecordRef;
        FldRef: FieldRef;
        PKRef: KeyRef;
        Values: JsonObject;
        ValueTok: JsonToken;
        FieldNames: JsonArray;
        FieldName: Text;
        PKFieldNos: List of [Integer];
        Idx: Integer;
        FieldNo: Integer;
    begin
        RecRef.Open(Helper.ResolveTable(Executor.GetText(Spec, 'doctype')));
        if not RecRef.WritePermission() then
            Error(NoInsertPermissionErr, RecRef.Caption());
        RecRef.Init();
        Values := GetValues();

        // Fixed values from the relay's filters (for example "Document Type" =
        // Order) and any primary-key value given are set before the insert, so
        // number series and insert triggers see the right document type.
        SetFixedValues(RecRef);
        PKRef := RecRef.KeyIndex(1);
        for Idx := 1 to PKRef.FieldCount() do
            PKFieldNos.Add(PKRef.FieldIndex(Idx).Number());
        // Arrays (a document's lines) are not header fields; they are inserted after the header.
        foreach FieldName in Values.Keys() do begin
            Values.Get(FieldName, ValueTok);
            if IsFieldValue(ValueTok) then begin
                FieldNo := Helper.ResolveField(RecRef, FieldName);
                if PKFieldNos.Contains(FieldNo) then begin
                    FldRef := RecRef.Field(FieldNo);
                    Helper.ValidateFromJson(FldRef, ValueTok);
                end;
            end;
        end;
        RecRef.Insert(true);

        foreach FieldName in Values.Keys() do begin
            Values.Get(FieldName, ValueTok);
            if IsFieldValue(ValueTok) then begin
                FieldNo := Helper.ResolveField(RecRef, FieldName);
                if not PKFieldNos.Contains(FieldNo) then begin
                    FldRef := RecRef.Field(FieldNo);
                    Helper.ValidateFromJson(FldRef, ValueTok);
                end;
            end;
        end;
        RecRef.Modify(true);
        DocumentLines.InsertLines(RecRef, Values);

        Result := Helper.RecordToJson(RecRef, ResultFields(RecRef, Values, FieldNames));
        DocumentLines.AddLinesToJson(RecRef, Result);
        ResultRecordId := RecRef.RecordId();
    end;

    local procedure UpdateRecord()
    var
        RecRef: RecordRef;
        FldRef: FieldRef;
        Values: JsonObject;
        ValueTok: JsonToken;
        FieldNames: JsonArray;
        FieldName: Text;
    begin
        RecRef.Open(Helper.ResolveTable(Executor.GetText(Spec, 'doctype')));
        if not RecRef.WritePermission() then
            Error(NoModifyPermissionErr, RecRef.Caption());
        Executor.FindByName(RecRef, Spec);
        Values := GetValues();
        if DocumentLines.HasLines(RecRef, Values) then
            Error(LinesOnUpdateErr, RecRef.Caption());
        foreach FieldName in Values.Keys() do begin
            Values.Get(FieldName, ValueTok);
            if (not ValueTok.IsArray()) and (not ValueTok.IsObject()) then begin
                FldRef := RecRef.Field(Helper.ResolveField(RecRef, FieldName));
                Helper.ValidateFromJson(FldRef, ValueTok);
            end;
        end;
        RecRef.Modify(true);

        Result := Helper.RecordToJson(RecRef, ResultFields(RecRef, Values, FieldNames));
        ResultRecordId := RecRef.RecordId();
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

    local procedure IsFieldValue(ValueTok: JsonToken): Boolean
    begin
        exit(not (ValueTok.IsArray() or ValueTok.IsObject()));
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

    /// <summary>The primary key plus every field that was set, for the reply.</summary>
    local procedure ResultFields(var RecRef: RecordRef; Values: JsonObject; var FieldNames: JsonArray): JsonArray
    var
        PKRef: KeyRef;
        FieldName: Text;
        Idx: Integer;
    begin
        PKRef := RecRef.KeyIndex(1);
        for Idx := 1 to PKRef.FieldCount() do
            FieldNames.Add(PKRef.FieldIndex(Idx).Name());
        foreach FieldName in Values.Keys() do
            FieldNames.Add(FieldName);
        exit(FieldNames);
    end;
}
