namespace Zeetech.NovizAI;

using Microsoft.Foundation.Reporting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Utilities;
using System.Utilities;

/// <summary>
/// The buttons under a single-record answer, done the way Business Central
/// does them itself:
///   Download PDF             the document's report from Report Selections (what
///                            the document's own Print action uses), saved as PDF
///   Open in Business Central the record's own card (Page Management)
/// </summary>
codeunit 73725081 "NVZ Noviz AI Document Actions"
{
    Access = Internal;

    var
        NoReportErr: Label 'No report is set up for %1 in Report Selections.', Comment = '%1 = document caption';
        FileNameTxt: Label '%1 %2.pdf', Comment = '%1 = document caption, %2 = document number', Locked = true;

    /// <summary>Whether Business Central has a report to print this record as a document.</summary>
    procedure CanDownloadPdf(RecId: RecordId): Boolean
    var
        Usage: Enum "Report Selection Usage";
    begin
        exit(TryGetUsage(RecId, Usage) and (ReportIdFor(Usage) <> 0));
    end;

    procedure DownloadPdf(RecId: RecordId)
    var
        TempBlob: Codeunit "Temp Blob";
        RecRef: RecordRef;
        Usage: Enum "Report Selection Usage";
        OutStr: OutStream;
        InStr: InStream;
        ReportId: Integer;
        FileName: Text;
    begin
        RecRef.Open(RecId.TableNo());
        RecRef.Get(RecId);
        if TryGetUsage(RecId, Usage) then
            ReportId := ReportIdFor(Usage);
        if ReportId = 0 then
            Error(NoReportErr, RecRef.Caption());
        RecRef.SetRecFilter();
        TempBlob.CreateOutStream(OutStr);
        Report.SaveAs(ReportId, '', ReportFormat::Pdf, OutStr, RecRef);
        TempBlob.CreateInStream(InStr);
        FileName := StrSubstNo(FileNameTxt, RecRef.Caption(), DocumentNo(RecRef));
        DownloadFromStream(InStr, '', '', '', FileName);
    end;

    procedure Open(RecId: RecordId)
    var
        PageManagement: Codeunit "Page Management";
        RecRef: RecordRef;
    begin
        RecRef.Open(RecId.TableNo());
        RecRef.Get(RecId);
        PageManagement.PageRun(RecRef);
    end;

    local procedure TryGetUsage(RecId: RecordId; var Usage: Enum "Report Selection Usage"): Boolean
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        RecRef: RecordRef;
    begin
        case RecId.TableNo() of
            Database::"Sales Header":
                begin
                    RecRef.Open(RecId.TableNo());
                    RecRef.Get(RecId);
                    RecRef.SetTable(SalesHeader);
                    case SalesHeader."Document Type" of
                        SalesHeader."Document Type"::Quote:
                            Usage := Usage::"S.Quote";
                        SalesHeader."Document Type"::Order:
                            Usage := Usage::"S.Order";
                        SalesHeader."Document Type"::Invoice:
                            Usage := Usage::"S.Invoice Draft";
                        SalesHeader."Document Type"::"Blanket Order":
                            Usage := Usage::"S.Blanket";
                        SalesHeader."Document Type"::"Return Order":
                            Usage := Usage::"S.Return";
                        else
                            exit(false);
                    end;
                end;
            Database::"Purchase Header":
                begin
                    RecRef.Open(RecId.TableNo());
                    RecRef.Get(RecId);
                    RecRef.SetTable(PurchaseHeader);
                    case PurchaseHeader."Document Type" of
                        PurchaseHeader."Document Type"::Quote:
                            Usage := Usage::"P.Quote";
                        PurchaseHeader."Document Type"::Order:
                            Usage := Usage::"P.Order";
                        PurchaseHeader."Document Type"::"Blanket Order":
                            Usage := Usage::"P.Blanket";
                        PurchaseHeader."Document Type"::"Return Order":
                            Usage := Usage::"P.Return";
                        else
                            exit(false);
                    end;
                end;
            Database::"Sales Invoice Header":
                Usage := Usage::"S.Invoice";
            Database::"Sales Cr.Memo Header":
                Usage := Usage::"S.Cr.Memo";
            Database::"Sales Shipment Header":
                Usage := Usage::"S.Shipment";
            Database::"Purch. Inv. Header":
                Usage := Usage::"P.Invoice";
            Database::"Purch. Rcpt. Header":
                Usage := Usage::"P.Receipt";
            else
                exit(false);
        end;
        exit(true);
    end;

    local procedure ReportIdFor(Usage: Enum "Report Selection Usage"): Integer
    var
        ReportSelections: Record "Report Selections";
    begin
        ReportSelections.SetRange(Usage, Usage);
        ReportSelections.SetFilter("Report ID", '<>0');
        if ReportSelections.FindFirst() then
            exit(ReportSelections."Report ID");
        exit(0);
    end;

    local procedure DocumentNo(var RecRef: RecordRef): Text
    var
        PKRef: KeyRef;
    begin
        PKRef := RecRef.KeyIndex(1);
        exit(Format(PKRef.FieldIndex(PKRef.FieldCount()).Value()));
    end;
}
