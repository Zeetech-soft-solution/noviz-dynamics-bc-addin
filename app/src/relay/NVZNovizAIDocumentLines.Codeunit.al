namespace Zeetech.NovizAI;

/// <summary>
/// Lines of quotes and orders (the relay's "items"). In Business Central the
/// lines are their own table, linked to the header by Document Type and
/// Document No.:
///   Sales Header    -> Sales Line
///   Purchase Header -> Purchase Line
/// A get_doc on a header returns its lines under the lines table's name; a
/// create_doc with an array under that name inserts the lines after the
/// header. Each line is Type = Item unless the relay says otherwise, and its
/// fields are set with Validate in the order a user enters them, so prices,
/// units of measure and locations follow Business Central's own rules.
/// </summary>
codeunit 73725080 "NVZ Noviz AI Document Lines"
{
    Access = Internal;

    var
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        SalesHeaderTok: Label 'Sales Header', Locked = true;
        PurchaseHeaderTok: Label 'Purchase Header', Locked = true;
        SalesLineTok: Label 'Sales Line', Locked = true;
        PurchaseLineTok: Label 'Purchase Line', Locked = true;
        DocumentTypeTok: Label 'Document Type', Locked = true;
        DocumentNoTok: Label 'Document No.', Locked = true;
        LineNoTok: Label 'Line No.', Locked = true;
        TypeTok: Label 'Type', Locked = true;
        ItemTok: Label 'Item', Locked = true;
        LineAmountTok: Label 'Line Amount', Locked = true;
        HeaderNoTok: Label 'No.', Locked = true;
        // Validation order of a line, as a user fills it in: what it is, where from, how many, which unit, what price.
        ValidationOrderTok: Label 'Type,No.,Variant Code,Location Code,Quantity,Unit of Measure Code,Unit Price,Direct Unit Cost,Line Discount %', Locked = true;
        // The line fields returned with a header.
        ReadFieldsTok: Label 'Line No.,Type,No.,Description,Quantity,Unit of Measure Code,Unit Price,Direct Unit Cost,Line Discount %,Line Amount,Location Code,Requested Delivery Date,Expected Receipt Date', Locked = true;
        NoLinesErr: Label '%1 has no lines table.', Comment = '%1 = table caption';
        NoLinePermissionErr: Label 'You do not have permission to create %1.', Comment = '%1 = table caption';

    /// <summary>The name of a header table's lines table, or '' when the table has no lines.</summary>
    procedure LinesTableName(var HeaderRef: RecordRef): Text
    begin
        case HeaderRef.Name() of
            SalesHeaderTok:
                exit(SalesLineTok);
            PurchaseHeaderTok:
                exit(PurchaseLineTok);
        end;
        exit('');
    end;

    /// <summary>Adds the header's lines to its JSON row, under the lines table's name.</summary>
    procedure AddLinesToJson(var HeaderRef: RecordRef; var Row: JsonObject)
    var
        LineRef: RecordRef;
        Lines: JsonArray;
        Fields: JsonArray;
        FieldName: Text;
    begin
        if LinesTableName(HeaderRef) = '' then
            exit;
        Helper.OpenForRead(LineRef, LinesTableName(HeaderRef));
        FilterLines(HeaderRef, LineRef);
        foreach FieldName in ReadFieldsTok.Split(',') do
            Fields.Add(FieldName);
        if LineRef.FindSet() then
            repeat
                Lines.Add(Helper.RecordToJson(LineRef, Fields));
            until LineRef.Next() = 0;
        Row.Add(LinesTableName(HeaderRef), Lines);
    end;

    /// <summary>Inserts the lines given under the lines table's name in Values, after the header exists.</summary>
    procedure InsertLines(var HeaderRef: RecordRef; Values: JsonObject)
    var
        LinesTok: JsonToken;
        LineTok: JsonToken;
        LineNo: Integer;
    begin
        if LinesTableName(HeaderRef) = '' then
            exit;
        if not Values.Get(LinesTableName(HeaderRef), LinesTok) then
            exit;
        if not LinesTok.IsArray() then
            exit;
        LineNo := LastLineNo(HeaderRef);
        foreach LineTok in LinesTok.AsArray() do
            if LineTok.IsObject() then begin
                LineNo += 10000;
                InsertLine(HeaderRef, LineNo, LineTok.AsObject());
            end;
    end;

    /// <summary>Whether Values carries lines for this header (used to refuse line changes on update).</summary>
    procedure HasLines(var HeaderRef: RecordRef; Values: JsonObject): Boolean
    begin
        if LinesTableName(HeaderRef) = '' then
            exit(false);
        exit(Values.Contains(LinesTableName(HeaderRef)));
    end;

    local procedure InsertLine(var HeaderRef: RecordRef; LineNo: Integer; LineValues: JsonObject)
    var
        LineRef: RecordRef;
        FldRef: FieldRef;
        ValueTok: JsonToken;
        ItemTypeTok: JsonToken;
        FieldName: Text;
        Ordered: List of [Text];
    begin
        LineRef.Open(Helper.ResolveTable(LinesTableName(HeaderRef)));
        if not LineRef.WritePermission() then
            Error(NoLinePermissionErr, LineRef.Caption());
        LineRef.Init();
        LineRef.Field(Helper.ResolveField(LineRef, DocumentTypeTok)).Value := HeaderRef.Field(Helper.ResolveField(HeaderRef, DocumentTypeTok)).Value;
        LineRef.Field(Helper.ResolveField(LineRef, DocumentNoTok)).Value := HeaderRef.Field(Helper.ResolveField(HeaderRef, HeaderNoTok)).Value;
        LineRef.Field(Helper.ResolveField(LineRef, LineNoTok)).Value := LineNo;

        if not LineValues.Contains(TypeTok) then begin
            ItemTypeTok.ReadFrom('"' + ItemTok + '"');
            FldRef := LineRef.Field(Helper.ResolveField(LineRef, TypeTok));
            Helper.ValidateFromJson(FldRef, ItemTypeTok);
        end;

        // Known fields in the order a user enters them, then anything else given.
        Ordered := ValidationOrderTok.Split(',');
        foreach FieldName in Ordered do
            if LineValues.Get(FieldName, ValueTok) then
                ValidateLineField(LineRef, FieldName, ValueTok);
        foreach FieldName in LineValues.Keys() do
            if (not Ordered.Contains(FieldName)) and (FieldName <> LineAmountTok) then begin
                LineValues.Get(FieldName, ValueTok);
                ValidateLineField(LineRef, FieldName, ValueTok);
            end;
        LineRef.Insert(true);
    end;

    local procedure ValidateLineField(var LineRef: RecordRef; FieldName: Text; ValueTok: JsonToken)
    var
        FldRef: FieldRef;
    begin
        if ValueTok.IsArray() or ValueTok.IsObject() then
            exit;
        FldRef := LineRef.Field(Helper.ResolveField(LineRef, FieldName));
        Helper.ValidateFromJson(FldRef, ValueTok);
    end;

    local procedure LastLineNo(var HeaderRef: RecordRef): Integer
    var
        LineRef: RecordRef;
        LineNo: Integer;
    begin
        LineRef.Open(Helper.ResolveTable(LinesTableName(HeaderRef)));
        FilterLines(HeaderRef, LineRef);
        if not LineRef.FindLast() then
            exit(0);
        LineNo := LineRef.Field(Helper.ResolveField(LineRef, LineNoTok)).Value();
        exit(LineNo);
    end;

    /// <summary>The lines of a header (its document type and number).</summary>
    procedure FilterLinesOf(var HeaderRef: RecordRef; var LineRef: RecordRef)
    begin
        FilterLines(HeaderRef, LineRef);
    end;

    local procedure FilterLines(var HeaderRef: RecordRef; var LineRef: RecordRef)
    begin
        if LinesTableName(HeaderRef) = '' then
            Error(NoLinesErr, HeaderRef.Caption());
        LineRef.Field(Helper.ResolveField(LineRef, DocumentTypeTok)).SetRange(HeaderRef.Field(Helper.ResolveField(HeaderRef, DocumentTypeTok)).Value());
        LineRef.Field(Helper.ResolveField(LineRef, DocumentNoTok)).SetRange(HeaderRef.Field(Helper.ResolveField(HeaderRef, HeaderNoTok)).Value());
    end;
}
