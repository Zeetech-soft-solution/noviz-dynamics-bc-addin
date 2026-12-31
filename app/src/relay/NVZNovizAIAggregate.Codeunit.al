namespace Zeetech.NovizAI;

using Microsoft.Finance.GeneralLedger.Setup;
using System.Reflection;

/// <summary>
/// Grouped figures computed inside Business Central, as the signed-in user, for
/// the relay's grouped answers: one round trip instead of every row paged to
/// the relay. The same contract as the Noviz AI ERPNext and Odoo apps:
///   {kind: "aggregate", doctype, filters, group_by, metrics: [{name, op, field, filters}],
///    carry_fields, sort ("metric" or "key"), page_index, page_count, all_groups}
///   returns {groups: [{key, each metric by its name, the carried fields}], totalGroups, pageIndex, pageCount, hasMore, overall}
/// A metric's own filters win over the shared filters on the same field. A
/// group's key is the value as a list shows it; an empty value is "(none)".
/// sum and count are 0 for a group with no records of that metric, the others empty.
/// A document's amounts are in its own currency: they are taken in local currency, at the document's own
/// exchange rate, so that documents in different currencies add up. Not when the question is by currency
/// (grouped or filtered by "Currency Code"): then each currency keeps its own amounts.
/// </summary>
codeunit 73725088 "NVZ Noviz AI Aggregate"
{
    Access = Internal;

    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        AmountPrecision: Decimal;
        Sums: Dictionary of [Text, Decimal];
        Counts: Dictionary of [Text, Integer];
        Bests: Dictionary of [Text, Decimal];
        BestTexts: Dictionary of [Text, Text];
        Carried: Dictionary of [Text, Text];
        KnownKeys: Dictionary of [Text, Boolean];
        NeedsMetricErr: Label 'An aggregate call needs a table and at least one metric.';
        TooManyMetricsErr: Label 'At most %1 metrics in one aggregate call.', Comment = '%1 = number of metrics';
        UnsupportedOpErr: Label 'Unsupported aggregate op "%1".', Comment = '%1 = op';
        NeedsFieldErr: Label 'A "%1" figure needs a number field (or a date for min and max).', Comment = '%1 = op';
        TooManyGroupsErr: Label 'More than %1 groups; narrow the question.', Comment = '%1 = number of groups';
        NoneTok: Label '(none)', Locked = true;
        OverallTok: Label '#overall', Locked = true;
        SepTok: Label '|', Locked = true;
        CurrencyFactorTok: Label 'Currency Factor', Locked = true;
        CurrencyCodeTok: Label 'Currency Code', Locked = true;
        AmountTok: Label 'Amount', Locked = true;
        LocalTok: Label '(LCY)', Locked = true;

    procedure Run(Spec: JsonObject) Result: JsonObject
    var
        TempBuffer: Record "NVZ Noviz AI Group Buffer" temporary;
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        Metrics: JsonArray;
        Metric: JsonObject;
        Tok: JsonToken;
        Names: List of [Text];
        Ops: List of [Text];
        TextFigure: List of [Boolean];
        GroupKeys: List of [Text];
        Groups: JsonArray;
        Overall: JsonObject;
        TableName: Text;
        GroupBy: Text;
        Name: Text;
        GroupKey: Text;
        PageIndex: Integer;
        PageCount: Integer;
        Start: Integer;
        Index: Integer;
        Taken: Integer;
        IsText: Boolean;
    begin
        TableName := Executor.GetText(Spec, 'doctype');
        Metrics := Executor.GetArray(Spec, 'metrics');
        if (TableName = '') or (Metrics.Count() = 0) then
            Error(NeedsMetricErr);
        if Metrics.Count() > MaxMetrics() then
            Error(TooManyMetricsErr, MaxMetrics());
        GroupBy := Executor.GetText(Spec, 'group_by');

        foreach Tok in Metrics do begin
            Metric := Tok.AsObject();
            Name := Executor.GetText(Metric, 'name');
            if Name = '' then
                Name := Executor.GetText(Metric, 'op') + '_' + Executor.GetText(Metric, 'field');
            Names.Add(Name);
            Ops.Add(Executor.GetText(Metric, 'op'));
            ReadMetric(Spec, Metric, Name, TableName, GroupBy, GroupKeys, IsText);
            TextFigure.Add(IsText);
            Overall.Add(Name, Figure(Ops.Get(Names.Count()), Name + SepTok + OverallTok, IsText));
        end;
        if GroupBy <> '' then
            ReadCarried(Spec, TableName, GroupBy, GroupKeys);

        // Every group, sorted by Business Central: by key, or by the first figure, highest first.
        foreach GroupKey in GroupKeys do begin
            TempBuffer.Init();
            TempBuffer."Group Key" := CopyStr(GroupKey, 1, MaxStrLen(TempBuffer."Group Key"));
            SetSortValue(TempBuffer, Ops.Get(1), Names.Get(1) + SepTok + GroupKey, TextFigure.Get(1));
            if TempBuffer.Insert() then;
        end;
        if Executor.GetText(Spec, 'sort') = 'key' then
            TempBuffer.SetCurrentKey("Group Key")
        else
            if TextFigure.Get(1) then begin
                TempBuffer.SetCurrentKey("Empty Rank", "Sort Text", "Group Key");
                TempBuffer.Ascending(false);
            end else
                TempBuffer.SetCurrentKey("Empty Rank", "Sort Value", "Group Key");

        if GetBool(Spec, 'all_groups') then begin
            if GroupKeys.Count() > MaxAllGroups() then
                Error(TooManyGroupsErr, MaxAllGroups());
            PageIndex := 1;
            PageCount := GroupKeys.Count();
            if PageCount < 1 then
                PageCount := 1;
        end else begin
            PageCount := GetInt(Spec, 'page_count', MaxPage());
            if (PageCount < 1) or (PageCount > MaxPage()) then
                PageCount := MaxPage();
            PageIndex := GetInt(Spec, 'page_index', 1);
            if PageIndex < 1 then
                PageIndex := 1;
        end;
        Start := (PageIndex - 1) * PageCount;
        Index := 0;
        Taken := 0;

        if TempBuffer.FindSet() then
            repeat
                if (Index >= Start) and (Taken < PageCount) then begin
                    Groups.Add(GroupJson(TempBuffer."Group Key", Names, Ops, TextFigure));
                    Taken += 1;
                end;
                Index += 1;
            until TempBuffer.Next() = 0;

        Result.Add('groups', Groups);
        Result.Add('totalGroups', GroupKeys.Count());
        Result.Add('pageIndex', PageIndex);
        Result.Add('pageCount', PageCount);
        Result.Add('hasMore', Start + PageCount < GroupKeys.Count());
        Result.Add('overall', Overall);
    end;

    /// <summary>One metric over the records its filters select: per group and over all, in one pass.</summary>
    local procedure ReadMetric(Spec: JsonObject; Metric: JsonObject; Name: Text; TableName: Text; GroupBy: Text; var GroupKeys: List of [Text]; var IsText: Boolean)
    var
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        RecRef: RecordRef;
        ValueRef: FieldRef;
        Op: Text;
        FieldName: Text;
        GroupKey: Text;
        GroupFieldNo: Integer;
        ValueFieldNo: Integer;
        FactorFieldNo: Integer;
    begin
        Op := Executor.GetText(Metric, 'op');
        if not (Op in ['sum', 'avg', 'min', 'max', 'count']) then
            Error(UnsupportedOpErr, Op);
        FieldName := Executor.GetText(Metric, 'field');
        Helper.OpenForRead(RecRef, TableName);
        ApplyMerged(RecRef, Executor.GetArray(Spec, 'filters'), Executor.GetArray(Metric, 'filters'));
        if GroupBy <> '' then
            GroupFieldNo := Helper.ResolveField(RecRef, GroupBy);
        if Op <> 'count' then begin
            if FieldName = '' then
                Error(NeedsFieldErr, Op);
            ValueFieldNo := Helper.ResolveField(RecRef, FieldName);
            ValueRef := RecRef.Field(ValueFieldNo);
            IsText := ValueRef.Type in [FieldType::Date, FieldType::DateTime];
            if not (ValueRef.Type in [FieldType::Decimal, FieldType::Integer, FieldType::BigInteger]) and not (IsText and (Op in ['min', 'max'])) then
                Error(NeedsFieldErr, Op);
            FactorFieldNo := CurrencyFactorFieldNo(RecRef, ValueRef, GroupBy);
        end;
        if not RecRef.FindSet() then
            exit;
        repeat
            Add(Op, Name + SepTok + OverallTok, RecRef, ValueFieldNo, FactorFieldNo, IsText);
            if GroupFieldNo <> 0 then begin
                GroupKey := KeyOf(RecRef, GroupBy);
                if not KnownKeys.ContainsKey(GroupKey) then begin
                    KnownKeys.Add(GroupKey, true);
                    GroupKeys.Add(GroupKey);
                end;
                Add(Op, Name + SepTok + GroupKey, RecRef, ValueFieldNo, FactorFieldNo, IsText);
            end;
        until RecRef.Next() = 0;
    end;

    local procedure Add(Op: Text; Slot: Text; var RecRef: RecordRef; ValueFieldNo: Integer; FactorFieldNo: Integer; IsText: Boolean)
    var
        ValueRef: FieldRef;
        Value: Decimal;
        ValueText: Text;
        Count: Integer;
    begin
        if Counts.Get(Slot, Count) then;
        Counts.Set(Slot, Count + 1);
        if Op = 'count' then
            exit;
        ValueRef := RecRef.Field(ValueFieldNo);
        if ValueRef.Class = FieldClass::FlowField then
            ValueRef.CalcField();
        if IsText then begin
            ValueText := DateText(ValueRef);
            if ValueText = '' then
                exit;
            if not BestTexts.ContainsKey(Slot) then
                BestTexts.Set(Slot, ValueText)
            else
                if ((Op = 'max') and (ValueText > BestTexts.Get(Slot))) or ((Op = 'min') and (ValueText < BestTexts.Get(Slot))) then
                    BestTexts.Set(Slot, ValueText);
            exit;
        end;
        Value := NumberOf(ValueRef);
        if FactorFieldNo <> 0 then
            Value := InLocalCurrency(Value, RecRef.Field(FactorFieldNo).Value());
        if Op in ['sum', 'avg'] then begin
            if Sums.ContainsKey(Slot) then
                Value += Sums.Get(Slot);
            Sums.Set(Slot, Value);
            exit;
        end;
        if not Bests.ContainsKey(Slot) then
            Bests.Set(Slot, Value)
        else
            if ((Op = 'max') and (Value > Bests.Get(Slot))) or ((Op = 'min') and (Value < Bests.Get(Slot))) then
                Bests.Set(Slot, Value);
    end;

    /// <summary>The field with a document's exchange rate when its amounts are in its own currency; 0 when the figure needs no conversion.</summary>
    local procedure CurrencyFactorFieldNo(var RecRef: RecordRef; var ValueRef: FieldRef; GroupBy: Text): Integer
    var
        Fld: Record Field;
    begin
        if (ValueRef.Type <> FieldType::Decimal) or not ValueRef.Name().Contains(AmountTok) or ValueRef.Name().Contains(LocalTok) then
            exit(0);
        if GroupBy = CurrencyCodeTok then
            exit(0);
        Fld.SetRange(TableNo, RecRef.Number());
        Fld.SetRange(FieldName, CurrencyCodeTok);
        if Fld.FindFirst() then
            if RecRef.Field(Fld."No.").GetFilter() <> '' then
                exit(0);
        Fld.SetRange(FieldName, CurrencyFactorTok);
        if Fld.FindFirst() then
            exit(Fld."No.");
        exit(0);
    end;

    /// <summary>As Business Central posts it: the amount divided by the document's factor, rounded; no factor is local currency.</summary>
    local procedure InLocalCurrency(Value: Decimal; Factor: Decimal): Decimal
    begin
        if Factor = 0 then
            exit(Value);
        if AmountPrecision = 0 then begin
            GeneralLedgerSetup.Get();
            AmountPrecision := GeneralLedgerSetup."Amount Rounding Precision";
            if AmountPrecision = 0 then
                AmountPrecision := 0.01;
        end;
        exit(Round(Value / Factor, AmountPrecision));
    end;

    /// <summary>A figure as JSON: sum and count are 0 when nothing was read, the others empty.</summary>
    local procedure Figure(Op: Text; Slot: Text; IsText: Boolean) Value: JsonValue
    var
        Count: Integer;
    begin
        if not Counts.Get(Slot, Count) then
            Count := 0;
        case Op of
            'count':
                Value.SetValue(Count);
            'sum':
                if Sums.ContainsKey(Slot) then
                    Value.SetValue(Sums.Get(Slot))
                else
                    Value.SetValue(0);
            'avg':
                if (Count > 0) and Sums.ContainsKey(Slot) then
                    Value.SetValue(Sums.Get(Slot) / Count)
                else
                    Value.SetValueToNull();
            else
                if IsText and BestTexts.ContainsKey(Slot) then
                    Value.SetValue(BestTexts.Get(Slot))
                else
                    if (not IsText) and Bests.ContainsKey(Slot) then
                        Value.SetValue(Bests.Get(Slot))
                    else
                        Value.SetValueToNull();
        end;
    end;

    local procedure SetSortValue(var TempBuffer: Record "NVZ Noviz AI Group Buffer" temporary; Op: Text; Slot: Text; IsText: Boolean)
    var
        Value: JsonValue;
    begin
        Value := Figure(Op, Slot, IsText);
        if IsText then begin
            // Iterated highest first (descending): a value ranks above none.
            if Value.IsNull() then
                TempBuffer."Empty Rank" := 0
            else begin
                TempBuffer."Empty Rank" := 1;
                TempBuffer."Sort Text" := CopyStr(Value.AsText(), 1, MaxStrLen(TempBuffer."Sort Text"));
            end;
            exit;
        end;
        if Value.IsNull() then
            TempBuffer."Empty Rank" := 1
        else begin
            TempBuffer."Empty Rank" := 0;
            TempBuffer."Sort Value" := -Value.AsDecimal();
        end;
    end;

    local procedure GroupJson(GroupKey: Text; Names: List of [Text]; Ops: List of [Text]; TextFigure: List of [Boolean]) Group: JsonObject
    var
        CarriedRow: JsonObject;
        CarriedJson: Text;
        FieldKey: Text;
        Tok: JsonToken;
        Index: Integer;
    begin
        Group.Add('key', GroupKey);
        for Index := 1 to Names.Count() do
            Group.Add(Names.Get(Index), Figure(Ops.Get(Index), Names.Get(Index) + SepTok + GroupKey, TextFigure.Get(Index)));
        if Carried.Get(GroupKey, CarriedJson) then
            if CarriedRow.ReadFrom(CarriedJson) then
                foreach FieldKey in CarriedRow.Keys() do
                    if not Group.Contains(FieldKey) then begin
                        CarriedRow.Get(FieldKey, Tok);
                        Group.Add(FieldKey, Tok);
                    end;
    end;

    /// <summary>Fields shown next to each group, read from the first record of each group (they belong to it).</summary>
    local procedure ReadCarried(Spec: JsonObject; TableName: Text; GroupBy: Text; GroupKeys: List of [Text])
    var
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        RecRef: RecordRef;
        CarryFields: JsonArray;
        Row: JsonObject;
        Tok: JsonToken;
        GroupKey: Text;
        RowJson: Text;
    begin
        CarryFields := Executor.GetArray(Spec, 'carry_fields');
        if CarryFields.Count() = 0 then
            exit;
        Helper.OpenForRead(RecRef, TableName);
        foreach Tok in Executor.GetArray(Spec, 'filters') do
            if Tok.IsArray() then
                Helper.ApplyFilter(RecRef, Tok.AsArray());
        if not RecRef.FindSet() then
            exit;
        repeat
            GroupKey := KeyOf(RecRef, GroupBy);
            if KnownKeys.ContainsKey(GroupKey) and not Carried.ContainsKey(GroupKey) then begin
                Row := Helper.RecordToJson(RecRef, CarryFields);
                Row.WriteTo(RowJson);
                Carried.Set(GroupKey, RowJson);
            end;
        until (RecRef.Next() = 0) or (Carried.Count() = GroupKeys.Count());
    end;

    /// <summary>The group's key: the value as a list shows it (Field Helper), "(none)" when empty.</summary>
    local procedure KeyOf(var RecRef: RecordRef; GroupBy: Text): Text
    var
        Names: JsonArray;
        Row: JsonObject;
        FieldKey: Text;
        Tok: JsonToken;
        KeyText: Text;
    begin
        Names.Add(GroupBy);
        Row := Helper.RecordToJson(RecRef, Names);
        foreach FieldKey in Row.Keys() do begin
            Row.Get(FieldKey, Tok);
            KeyText := Helper.TokenText(Tok);
        end;
        if KeyText = '' then
            exit(NoneTok);
        exit(KeyText);
    end;

    /// <summary>The shared filters, then the metric's own: its own win on the same field.</summary>
    local procedure ApplyMerged(var RecRef: RecordRef; Shared: JsonArray; Own: JsonArray)
    var
        OwnFields: List of [Text];
        Tok: JsonToken;
        FieldTok: JsonToken;
    begin
        foreach Tok in Own do
            if Tok.IsArray() then
                if Tok.AsArray().Get(0, FieldTok) then
                    OwnFields.Add(Helper.TokenText(FieldTok));
        foreach Tok in Shared do
            if Tok.IsArray() then
                if Tok.AsArray().Get(0, FieldTok) then
                    if not OwnFields.Contains(Helper.TokenText(FieldTok)) then
                        Helper.ApplyFilter(RecRef, Tok.AsArray());
        foreach Tok in Own do
            if Tok.IsArray() then
                Helper.ApplyFilter(RecRef, Tok.AsArray());
    end;

    local procedure NumberOf(var ValueRef: FieldRef): Decimal
    var
        Dec: Decimal;
        Int: Integer;
        Big: BigInteger;
    begin
        case ValueRef.Type of
            FieldType::Integer:
                begin
                    Int := ValueRef.Value();
                    exit(Int);
                end;
            FieldType::BigInteger:
                begin
                    Big := ValueRef.Value();
                    exit(Big);
                end;
        end;
        Dec := ValueRef.Value();
        exit(Dec);
    end;

    local procedure DateText(var ValueRef: FieldRef): Text
    var
        D: Date;
        DT: DateTime;
    begin
        if ValueRef.Type = FieldType::Date then begin
            D := ValueRef.Value();
            if D = 0D then
                exit('');
            exit(Format(D, 0, 9));
        end;
        DT := ValueRef.Value();
        if DT = 0DT then
            exit('');
        exit(Format(DT, 0, 9));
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

    local procedure GetBool(Obj: JsonObject; KeyName: Text): Boolean
    var
        Tok: JsonToken;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsValue() then
                if not Tok.AsValue().IsNull() then
                    exit(Tok.AsValue().AsBoolean());
        exit(false);
    end;

    local procedure MaxMetrics(): Integer
    begin
        exit(24);
    end;

    local procedure MaxPage(): Integer
    begin
        exit(20);
    end;

    local procedure MaxAllGroups(): Integer
    begin
        exit(25000);
    end;
}
