namespace Zeetech.NovizAI;

using System.Reflection;

/// <summary>
/// Generic table and field access for the relay's call specs. The relay sends
/// Business Central table and field NAMES (from its Business Central entity
/// map); this codeunit resolves them, applies filters, converts values and
/// turns records into JSON. Every read and write goes through RecordRef as
/// the signed-in user, so Business Central's own permissions always apply.
/// </summary>
codeunit 73725078 "NVZ Noviz AI Field Helper"
{
    Access = Internal;

    var
        UnknownTableErr: Label 'Business Central has no table named "%1".', Comment = '%1 = table name';
        BlockedTableErr: Label 'The table "%1" cannot be used by Noviz AI.', Comment = '%1 = table name';
        UnknownFieldErr: Label 'The table "%1" has no field named "%2".', Comment = '%1 = table name, %2 = field name';
        NoReadPermissionErr: Label 'You do not have permission to read %1.', Comment = '%1 = table caption';
        UnknownOptionErr: Label '"%1" is not a valid value for %2. Valid values: %3.', Comment = '%1 = value, %2 = field name, %3 = list of values';
        UnsupportedOperatorErr: Label 'The filter operator "%1" is not supported.', Comment = '%1 = operator';
        RecordNameTok: Label 'name', Locked = true;
        SortViewTok: Label 'SORTING("%1") ORDER(%2)', Locked = true, Comment = '%1 = field name, %2 = Ascending or Descending';
        AscendingTok: Label 'Ascending', Locked = true;
        DescendingTok: Label 'Descending', Locked = true;

    procedure ResolveTable(TableName: Text): Integer
    var
        AllObj: Record AllObjWithCaption;
        TableNo: Integer;
    begin
        AllObj.SetRange("Object Type", AllObj."Object Type"::Table);
        AllObj.SetRange("Object Name", CopyStr(TableName, 1, MaxStrLen(AllObj."Object Name")));
        if AllObj.FindFirst() then
            TableNo := AllObj."Object ID"
        else begin
            AllObj.SetRange("Object Name");
            AllObj.SetRange("Object Caption", CopyStr(TableName, 1, MaxStrLen(AllObj."Object Caption")));
            if not AllObj.FindFirst() then
                Error(UnknownTableErr, TableName);
            TableNo := AllObj."Object ID";
        end;
        if (TableNo >= 2000000000) or (TableNo = Database::"NVZ Noviz AI Setup") then
            Error(BlockedTableErr, TableName);
        exit(TableNo);
    end;

    procedure OpenForRead(var RecRef: RecordRef; TableName: Text)
    begin
        RecRef.Open(ResolveTable(TableName));
        if not RecRef.ReadPermission() then
            Error(NoReadPermissionErr, RecRef.Caption());
    end;

    procedure ResolveField(var RecRef: RecordRef; FieldName: Text): Integer
    var
        Fld: Record Field;
    begin
        // In the relay protocol "name" is always the record's own number
        // (ERPNext's name), even on tables that also have a "Name" field.
        if FieldName = RecordNameTok then
            exit(RecordNameFieldNo(RecRef));
        Fld.SetRange(TableNo, RecRef.Number());
        Fld.SetFilter(ObsoleteState, '<>%1', Fld.ObsoleteState::Removed);
        Fld.SetRange(FieldName, CopyStr(FieldName, 1, MaxStrLen(Fld.FieldName)));
        if Fld.FindFirst() then
            exit(Fld."No.");
        Fld.SetRange(FieldName);
        Fld.SetRange("Field Caption", CopyStr(FieldName, 1, MaxStrLen(Fld."Field Caption")));
        if Fld.FindFirst() then
            exit(Fld."No.");
        Error(UnknownFieldErr, RecRef.Name(), FieldName);
    end;

    /// <summary>The record's own number: the last field of the primary key.</summary>
    procedure RecordNameFieldNo(var RecRef: RecordRef): Integer
    var
        PKRef: KeyRef;
    begin
        PKRef := RecRef.KeyIndex(1);
        exit(PKRef.FieldIndex(PKRef.FieldCount()).Number());
    end;

    /// <summary>Applies one [field, operator, value] filter triple.</summary>
    procedure ApplyFilter(var RecRef: RecordRef; Triple: JsonArray)
    var
        FldRef: FieldRef;
        Tok: JsonToken;
        FieldName: Text;
        Op: Text;
        ValueTok: JsonToken;
    begin
        Triple.Get(0, Tok);
        FieldName := Tok.AsValue().AsText();
        Triple.Get(1, Tok);
        Op := Tok.AsValue().AsText();
        Triple.Get(2, ValueTok);
        FldRef := RecRef.Field(ResolveField(RecRef, FieldName));

        case Op of
            '=', '!=', '>', '<', '>=', '<=':
                SetComparisonFilter(FldRef, Op, TokenText(ValueTok));
            'like':
                SetLikeFilter(FldRef, TokenText(ValueTok));
            'in':
                SetInFilter(FldRef, ValueTok);
            'between':
                SetBetweenFilter(FldRef, ValueTok);
            else
                Error(UnsupportedOperatorErr, Op);
        end;
    end;

    local procedure SetComparisonFilter(var FldRef: FieldRef; Op: Text; ValueText: Text)
    var
        Prefix: Text;
        D: Date;
        DT: DateTime;
        Dec: Decimal;
        I: Integer;
        BI: BigInteger;
        B: Boolean;
    begin
        case Op of
            '=':
                Prefix := '';
            '!=':
                Prefix := '<>';
            else
                Prefix := Op;
        end;
        case FldRef.Type of
            FieldType::Date:
                begin
                    EvaluateDate(D, ValueText);
                    FldRef.SetFilter(Prefix + '%1', D);
                end;
            FieldType::DateTime:
                begin
                    Evaluate(DT, ValueText, 9);
                    FldRef.SetFilter(Prefix + '%1', DT);
                end;
            FieldType::Decimal:
                begin
                    Evaluate(Dec, ValueText, 9);
                    FldRef.SetFilter(Prefix + '%1', Dec);
                end;
            FieldType::Integer:
                begin
                    Evaluate(I, ValueText, 9);
                    FldRef.SetFilter(Prefix + '%1', I);
                end;
            FieldType::BigInteger:
                begin
                    Evaluate(BI, ValueText, 9);
                    FldRef.SetFilter(Prefix + '%1', BI);
                end;
            FieldType::Boolean:
                begin
                    Evaluate(B, ValueText, 9);
                    FldRef.SetFilter(Prefix + '%1', B);
                end;
            FieldType::Option:
                FldRef.SetFilter(Prefix + '%1', OptionIndex(FldRef, ValueText));
            else
                FldRef.SetFilter(Prefix + '%1', ValueText);
        end;
    end;

    local procedure SetLikeFilter(var FldRef: FieldRef; ValueText: Text)
    var
        Core: Text;
    begin
        if not (FldRef.Type in [FieldType::Text, FieldType::Code]) then begin
            SetComparisonFilter(FldRef, '=', DelChr(ValueText, '=', '%'));
            exit;
        end;
        Core := SafeFilterText(DelChr(ValueText, '=', '%'));
        if Core = '' then
            exit;
        FldRef.SetFilter('@*' + Core + '*');
    end;

    local procedure SetInFilter(var FldRef: FieldRef; ValueTok: JsonToken)
    var
        Item: JsonToken;
        FilterText: Text;
        Part: Text;
    begin
        if not ValueTok.IsArray() then begin
            SetComparisonFilter(FldRef, '=', TokenText(ValueTok));
            exit;
        end;
        foreach Item in ValueTok.AsArray() do begin
            if FldRef.Type = FieldType::Option then
                Part := Format(OptionIndex(FldRef, TokenText(Item)))
            else
                Part := SafeFilterText(TokenText(Item));
            if Part <> '' then begin
                if FilterText <> '' then
                    FilterText += '|';
                FilterText += Part;
            end;
        end;
        if FilterText <> '' then
            FldRef.SetFilter(FilterText);
    end;

    local procedure SetBetweenFilter(var FldRef: FieldRef; ValueTok: JsonToken)
    var
        FromTok: JsonToken;
        ToTok: JsonToken;
        FromDate: Date;
        ToDate: Date;
        FromDec: Decimal;
        ToDec: Decimal;
    begin
        ValueTok.AsArray().Get(0, FromTok);
        ValueTok.AsArray().Get(1, ToTok);
        case FldRef.Type of
            FieldType::Date:
                begin
                    EvaluateDate(FromDate, TokenText(FromTok));
                    EvaluateDate(ToDate, TokenText(ToTok));
                    FldRef.SetRange(FromDate, ToDate);
                end;
            FieldType::DateTime:
                begin
                    // A date range on a date-time field covers the whole of both days.
                    EvaluateDate(FromDate, CopyStr(TokenText(FromTok), 1, 10));
                    EvaluateDate(ToDate, CopyStr(TokenText(ToTok), 1, 10));
                    FldRef.SetRange(CreateDateTime(FromDate, 0T), CreateDateTime(ToDate, 235959.999T));
                end;
            FieldType::Decimal, FieldType::Integer, FieldType::BigInteger:
                begin
                    Evaluate(FromDec, TokenText(FromTok), 9);
                    Evaluate(ToDec, TokenText(ToTok), 9);
                    FldRef.SetRange(FromDec, ToDec);
                end;
            else
                FldRef.SetRange(TokenText(FromTok), TokenText(ToTok));
        end;
    end;

    /// <summary>Sorts by the given field: by a key that starts with it, otherwise by the field itself. Call before setting filters.</summary>
    procedure ApplySort(var RecRef: RecordRef; OrderBy: Text)
    var
        FldRef: FieldRef;
        KRef: KeyRef;
        SortField: Text;
        Descending: Boolean;
        FieldNo: Integer;
        KeyIdx: Integer;
        FirstPart: Text;
    begin
        if OrderBy = '' then
            exit;
        FirstPart := OrderBy;
        if StrPos(FirstPart, ',') > 0 then
            FirstPart := CopyStr(FirstPart, 1, StrPos(FirstPart, ',') - 1);
        FirstPart := DelChr(FirstPart, '<>', ' ');
        Descending := LowerCase(CopyStr(FirstPart, StrLen(FirstPart) - 4)) = ' desc';
        if Descending then
            SortField := CopyStr(FirstPart, 1, StrLen(FirstPart) - 5)
        else
            if LowerCase(CopyStr(FirstPart, StrLen(FirstPart) - 3)) = ' asc' then
                SortField := CopyStr(FirstPart, 1, StrLen(FirstPart) - 4)
            else
                SortField := FirstPart;
        if not TryResolveField(RecRef, SortField, FieldNo) then
            exit;
        for KeyIdx := 1 to RecRef.KeyCount() do begin
            KRef := RecRef.KeyIndex(KeyIdx);
            if KRef.Active() and (KRef.FieldIndex(1).Number() = FieldNo) then begin
                RecRef.CurrentKeyIndex(KeyIdx);
                RecRef.Ascending(not Descending);
                exit;
            end;
        end;
        // No key starts with the field ("Document Date" on Sales Header): Business
        // Central still sorts by any normal field. Called before the filters are set,
        // so SetView replaces nothing.
        FldRef := RecRef.Field(FieldNo);
        if FldRef.Class <> FieldClass::Normal then
            exit;
        if Descending then
            RecRef.SetView(StrSubstNo(SortViewTok, FldRef.Name(), DescendingTok))
        else
            RecRef.SetView(StrSubstNo(SortViewTok, FldRef.Name(), AscendingTok));
    end;

    [TryFunction]
    local procedure TryResolveField(var RecRef: RecordRef; FieldName: Text; var FieldNo: Integer)
    begin
        FieldNo := ResolveField(RecRef, FieldName);
    end;

    /// <summary>Sets a field from a JSON value, running the field's own validation.</summary>
    procedure ValidateFromJson(var FldRef: FieldRef; ValueTok: JsonToken)
    var
        ValueText: Text;
        D: Date;
        DT: DateTime;
        Dec: Decimal;
        I: Integer;
        BI: BigInteger;
        B: Boolean;
    begin
        ValueText := TokenText(ValueTok);
        case FldRef.Type of
            FieldType::Date:
                begin
                    if ValueText = '' then
                        D := 0D
                    else
                        EvaluateDate(D, ValueText);
                    FldRef.Validate(D);
                end;
            FieldType::DateTime:
                begin
                    Evaluate(DT, ValueText, 9);
                    FldRef.Validate(DT);
                end;
            FieldType::Decimal:
                begin
                    Evaluate(Dec, ValueText, 9);
                    FldRef.Validate(Dec);
                end;
            FieldType::Integer:
                begin
                    Evaluate(I, ValueText, 9);
                    FldRef.Validate(I);
                end;
            FieldType::BigInteger:
                begin
                    Evaluate(BI, ValueText, 9);
                    FldRef.Validate(BI);
                end;
            FieldType::Boolean:
                begin
                    Evaluate(B, ValueText, 9);
                    FldRef.Validate(B);
                end;
            FieldType::Option:
                FldRef.Validate(OptionIndex(FldRef, ValueText));
            else
                FldRef.Validate(CopyStr(ValueText, 1, FldRef.Length()));
        end;
    end;

    /// <summary>One record as JSON: the requested fields, or every normal field when none are named.</summary>
    procedure RecordToJson(var RecRef: RecordRef; FieldNames: JsonArray) Row: JsonObject
    var
        FldRef: FieldRef;
        Tok: JsonToken;
        Idx: Integer;
    begin
        if FieldNames.Count() > 0 then begin
            foreach Tok in FieldNames do
                if Tok.AsValue().AsText() = RecordNameTok then
                    Row.Add(RecordNameTok, Format(RecRef.Field(RecordNameFieldNo(RecRef)).Value()))
                else
                    if TryGetField(RecRef, Tok.AsValue().AsText(), FldRef) then
                        AddFieldValue(Row, FldRef);
            exit(Row);
        end;
        for Idx := 1 to RecRef.FieldCount() do begin
            FldRef := RecRef.FieldIndex(Idx);
            if (FldRef.Class = FieldClass::Normal) and IsJsonFriendly(FldRef) then
                AddFieldValue(Row, FldRef);
        end;
    end;

    [TryFunction]
    local procedure TryGetField(var RecRef: RecordRef; FieldName: Text; var FldRef: FieldRef)
    begin
        FldRef := RecRef.Field(ResolveField(RecRef, FieldName));
    end;

    local procedure IsJsonFriendly(FldRef: FieldRef): Boolean
    begin
        exit(not (FldRef.Type in [FieldType::Blob, FieldType::Media, FieldType::MediaSet, FieldType::RecordId, FieldType::TableFilter]));
    end;

    local procedure AddFieldValue(var Row: JsonObject; var FldRef: FieldRef)
    var
        Dec: Decimal;
        I: Integer;
        BI: BigInteger;
        B: Boolean;
        D: Date;
        DT: DateTime;
    begin
        if not IsJsonFriendly(FldRef) then
            exit;
        if FldRef.Class = FieldClass::FlowField then
            FldRef.CalcField();
        case FldRef.Type of
            FieldType::Decimal:
                begin
                    Dec := FldRef.Value();
                    Row.Add(FldRef.Name(), Dec);
                end;
            FieldType::Integer:
                begin
                    I := FldRef.Value();
                    Row.Add(FldRef.Name(), I);
                end;
            FieldType::BigInteger:
                begin
                    BI := FldRef.Value();
                    Row.Add(FldRef.Name(), BI);
                end;
            FieldType::Boolean:
                begin
                    B := FldRef.Value();
                    Row.Add(FldRef.Name(), B);
                end;
            FieldType::Date:
                begin
                    D := FldRef.Value();
                    if D = 0D then
                        Row.Add(FldRef.Name(), '')
                    else
                        Row.Add(FldRef.Name(), Format(D, 0, 9));
                end;
            FieldType::DateTime:
                begin
                    DT := FldRef.Value();
                    if DT = 0DT then
                        Row.Add(FldRef.Name(), '')
                    else
                        Row.Add(FldRef.Name(), Format(DT, 0, 9));
                end;
            else
                Row.Add(FldRef.Name(), Format(FldRef.Value()));
        end;
    end;

    /// <summary>Option / enum ordinal from its name or caption (case-insensitive), or from a number.</summary>
    procedure OptionIndex(var FldRef: FieldRef; ValueText: Text): Integer
    var
        Ordinal: Integer;
        Idx: Integer;
        Members: List of [Text];
        Captions: List of [Text];
    begin
        if Evaluate(Ordinal, ValueText) then
            exit(Ordinal);
        if FldRef.IsEnum() then
            exit(EnumOrdinal(FldRef, ValueText));
        Members := FldRef.OptionMembers().Split(',');
        Captions := FldRef.OptionCaption().Split(',');
        for Idx := 1 to Members.Count() do
            if LowerCase(Members.Get(Idx).Trim()) = LowerCase(ValueText) then
                exit(Idx - 1);
        for Idx := 1 to Captions.Count() do
            if LowerCase(Captions.Get(Idx).Trim()) = LowerCase(ValueText) then
                exit(Idx - 1);
        Error(UnknownOptionErr, ValueText, FldRef.Caption(), FldRef.OptionCaption());
    end;

    local procedure EnumOrdinal(var FldRef: FieldRef; ValueText: Text): Integer
    var
        Idx: Integer;
    begin
        for Idx := 1 to FldRef.EnumValueCount() do
            if (LowerCase(FldRef.GetEnumValueName(Idx)) = LowerCase(ValueText)) or
               (LowerCase(FldRef.GetEnumValueCaption(Idx)) = LowerCase(ValueText))
            then
                exit(FldRef.GetEnumValueOrdinal(Idx));
        Error(UnknownOptionErr, ValueText, FldRef.Caption(), FldRef.OptionCaption());
    end;

    local procedure EvaluateDate(var D: Date; ValueText: Text)
    begin
        // The relay always sends ISO dates (YYYY-MM-DD), never the user's locale format.
        if not Evaluate(D, CopyStr(ValueText, 1, 10), 9) then
            Evaluate(D, ValueText);
    end;

    procedure TokenText(Tok: JsonToken): Text
    begin
        if Tok.IsValue() then begin
            if Tok.AsValue().IsNull() then
                exit('');
            exit(Tok.AsValue().AsText());
        end;
        exit(Format(Tok));
    end;

    /// <summary>Removes Business Central filter-syntax characters from user text.</summary>
    local procedure SafeFilterText(Value: Text): Text
    begin
        // A single dot is ordinary text (J.Smith, a@b.com); only ".." is the range operator.
        Value := DelChr(Value, '=', '&|()<>=*@''"');
        while StrPos(Value, '..') > 0 do
            Value := Value.Replace('..', '.');
        exit(Value);
    end;
}
