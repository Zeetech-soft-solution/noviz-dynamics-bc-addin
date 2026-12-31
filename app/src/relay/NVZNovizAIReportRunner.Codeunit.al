namespace Zeetech.NovizAI;

using System.Utilities;

/// <summary>
/// Runs Business Central's own reports for the chat: the relay names the report
/// and its request-page options, Business Central computes every figure.
///   Run (run_report)  the report's dataset, as one row per key column
///   DownloadPdf       the same report in its standard layout
/// </summary>
codeunit 73725084 "NVZ Noviz AI Report Runner"
{
    Access = Internal;

    var
        Spec: JsonObject;
        Result: JsonArray;
        DatasetKeyTok: Label 'dataset', Locked = true;
        DataItemPathTok: Label '//DataItem[@name="%1"]', Locked = true, Comment = '%1 = data item name';
        ColumnPathTok: Label 'Columns/Column[@name="%1"]', Locked = true, Comment = '%1 = column name';
        XmlHeaderTok: Label '<?xml version="1.0" standalone="yes"?>', Locked = true;
        NoReportErr: Label 'The report "%1" could not be found.', Comment = '%1 = report name sent by the relay';

    trigger OnRun()
    begin
        Result := GetRows();
    end;

    procedure SetSpec(NewSpec: JsonObject)
    begin
        Spec := NewSpec;
        Clear(Result);
    end;

    procedure GetResult(): JsonArray
    begin
        exit(Result);
    end;

    /// <summary>Saves the report named in the relay's spec as a PDF, for the Download as PDF button.</summary>
    procedure DownloadPdf(SpecJson: Text)
    var
        TempBlob: Codeunit "Temp Blob";
        OutStr: OutStream;
        InStr: InStream;
        FileName: Text;
    begin
        Spec.ReadFrom(SpecJson);
        TempBlob.CreateOutStream(OutStr);
        Report.SaveAs(ReportId(), RequestParameters(), ReportFormat::Pdf, OutStr);
        TempBlob.CreateInStream(InStr);
        FileName := TextOf(Spec, 'title') + '.pdf';
        DownloadFromStream(InStr, '', '', '', FileName);
    end;

    local procedure GetRows(): JsonArray
    var
        TempBlob: Codeunit "Temp Blob";
        Doc: XmlDocument;
        Items: XmlNodeList;
        Item: XmlNode;
        LabelsItem: XmlNode;
        Totals: JsonObject;
        Row: JsonObject;
        Rows: JsonArray;
        Tok: JsonToken;
        Dataset: JsonObject;
        OutStr: OutStream;
        InStr: InStream;
        KeyColumn: Text;
        KeyValue: Text;
        RowKey: Text;
    begin
        Dataset := ObjectOf(ObjectOf(Spec, 'reportFilters'), DatasetKeyTok);
        TempBlob.CreateOutStream(OutStr, TextEncoding::UTF8);
        Report.SaveAs(ReportId(), RequestParameters(), ReportFormat::Xml, OutStr);
        TempBlob.CreateInStream(InStr, TextEncoding::UTF8);
        XmlDocument.ReadFrom(InStr, Doc);

        if Doc.SelectSingleNode(StrSubstNo(DataItemPathTok, TextOf(Dataset, 'labelsFrom')), LabelsItem) then;
        KeyColumn := TextOf(Dataset, 'key');
        Doc.SelectNodes(StrSubstNo(DataItemPathTok, TextOf(Dataset, 'dataItem')), Items);
        foreach Item in Items do begin
            KeyValue := ColumnText(Item, KeyColumn);
            if KeyValue <> '' then begin
                if not Totals.Contains(KeyValue) then
                    Totals.Add(KeyValue, NewRow(Item, LabelsItem, Dataset));
                Totals.Get(KeyValue, Tok);
                Row := Tok.AsObject();
                AddAmounts(Row, Item, LabelsItem, Dataset);
            end;
        end;
        foreach RowKey in Totals.Keys() do begin
            Totals.Get(RowKey, Tok);
            Rows.Add(Tok);
        end;
        exit(Rows);
    end;

    local procedure NewRow(Item: XmlNode; LabelsItem: XmlNode; Dataset: JsonObject): JsonObject
    var
        Row: JsonObject;
        Column: JsonToken;
        Zero: Decimal;
    begin
        foreach Column in ArrayOf(Dataset, 'text') do
            Row.Add(TextOf(Column.AsObject(), 'name'), ColumnText(Item, TextOf(Column.AsObject(), 'column')));
        foreach Column in ArrayOf(Dataset, 'amounts') do
            Row.Add(AmountName(Column.AsObject(), LabelsItem), Zero);
        exit(Row);
    end;

    local procedure AddAmounts(var Row: JsonObject; Item: XmlNode; LabelsItem: XmlNode; Dataset: JsonObject)
    var
        Column: JsonToken;
        Current: JsonToken;
        Amount: Decimal;
        Name: Text;
    begin
        foreach Column in ArrayOf(Dataset, 'amounts') do begin
            Name := AmountName(Column.AsObject(), LabelsItem);
            if not Evaluate(Amount, ColumnText(Item, TextOf(Column.AsObject(), 'column')), 9) then
                Amount := 0;
            Row.Get(Name, Current);
            Row.Replace(Name, Current.AsValue().AsDecimal() + Amount);
        end;
    end;

    /// <summary>A column's title: fixed by the relay, or the heading the report itself computed.</summary>
    local procedure AmountName(Column: JsonObject; LabelsItem: XmlNode): Text
    begin
        if Column.Contains('name') then
            exit(TextOf(Column, 'name'));
        exit(ColumnText(LabelsItem, TextOf(Column, 'labelColumn')));
    end;

    local procedure ColumnText(Item: XmlNode; ColumnName: Text): Text
    var
        Node: XmlNode;
    begin
        if Item.SelectSingleNode(StrSubstNo(ColumnPathTok, ColumnName), Node) then
            exit(Node.AsXmlElement().InnerText());
        exit('');
    end;

    local procedure ReportId(): Integer
    var
        Id: Integer;
    begin
        if not Evaluate(Id, TextOf(Spec, 'reportName')) then
            Error(NoReportErr, TextOf(Spec, 'reportName'));
        exit(Id);
    end;

    /// <summary>
    /// The report's request-page options in Business Central's own parameter format, as
    /// RunRequestPage returns it. Without the XML header Business Central reads the text
    /// as the name of saved report settings.
    /// </summary>
    local procedure RequestParameters(): Text
    var
        Root: XmlElement;
        Options: XmlElement;
        Filters: JsonObject;
        Tok: JsonToken;
        WriteOptions: XmlWriteOptions;
        AsOfOption: Text;
        Name: Text;
        Xml: Text;
    begin
        Filters := ObjectOf(Spec, 'reportFilters');
        Root := XmlElement.Create('ReportParameters');
        Root.SetAttribute('id', Format(ReportId()));
        Options := XmlElement.Create('Options');
        foreach Name in Filters.Keys() do
            if Name <> DatasetKeyTok then begin
                Filters.Get(Name, Tok);
                Options.Add(OptionElement(Name, Tok.AsValue().AsText()));
            end;
        // Reports "as of" a date run for today unless the question names one.
        AsOfOption := TextOf(ObjectOf(Filters, DatasetKeyTok), 'asOfOption');
        if (AsOfOption <> '') and not Filters.Contains(AsOfOption) then
            Options.Add(OptionElement(AsOfOption, Format(Today(), 0, 9)));
        Root.Add(Options);
        WriteOptions.PreserveWhitespace := true;
        Root.WriteTo(WriteOptions, Xml);
        exit(XmlHeaderTok + Xml);
    end;

    local procedure OptionElement(Name: Text; Value: Text): XmlElement
    var
        Option: XmlElement;
    begin
        Option := XmlElement.Create('Field');
        Option.SetAttribute('name', Name);
        Option.Add(XmlText.Create(Value));
        exit(Option);
    end;

    local procedure TextOf(Obj: JsonObject; KeyName: Text): Text
    var
        Tok: JsonToken;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsValue() then
                if not Tok.AsValue().IsNull() then
                    exit(Tok.AsValue().AsText());
        exit('');
    end;

    local procedure ObjectOf(Obj: JsonObject; KeyName: Text): JsonObject
    var
        Tok: JsonToken;
        Empty: JsonObject;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsObject() then
                exit(Tok.AsObject());
        exit(Empty);
    end;

    local procedure ArrayOf(Obj: JsonObject; KeyName: Text): JsonArray
    var
        Tok: JsonToken;
        Empty: JsonArray;
    begin
        if Obj.Get(KeyName, Tok) then
            if Tok.IsArray() then
                exit(Tok.AsArray());
        exit(Empty);
    end;
}
