namespace Zeetech.NovizAI;

using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using Microsoft.Sales.Document;
using Microsoft.Sales.Posting;
using System.Automation;

/// <summary>
/// Document actions (call kinds get_actions and run_action), as in the
/// ERPNext app: what this user can do next on one sales or purchase document,
/// and running it. Business Central owns the process: the actions offered are
/// the ones its own pages offer in the document's current state (Status, the
/// approval workflow, open approval entries for this user), and each one runs
/// through Business Central's own codeunits, so its checks, approval rules,
/// posting rules and error messages apply exactly as on the page.
///
/// get_actions -> {doctype, name, status, actions: [{kind: "workflow", action, label}]}
/// run_action  {action: {kind: "workflow", action}} -> {ok, doctype, name, status}
///
/// Used with Codeunit.Run for run_action, so a refused action rolls back.
/// </summary>
codeunit 73725083 "NVZ Noviz AI Doc Workflow"
{
    Access = Internal;

    trigger OnRun()
    begin
        Result := RunAction(Spec);
    end;

    var
        Spec: JsonObject;
        Result: JsonObject;
        SalesHeaderTok: Label 'Sales Header', Locked = true;
        PurchaseHeaderTok: Label 'Purchase Header', Locked = true;
        WorkflowKindTok: Label 'workflow', Locked = true;
        // Action ids (the protocol); their labels are what the user sees.
        ReleaseTok: Label 'Release', Locked = true;
        ReopenTok: Label 'Reopen', Locked = true;
        MakeOrderTok: Label 'Make Order', Locked = true;
        PostTok: Label 'Post', Locked = true;
        SendApprovalTok: Label 'Send Approval Request', Locked = true;
        CancelApprovalTok: Label 'Cancel Approval Request', Locked = true;
        ApproveTok: Label 'Approve', Locked = true;
        RejectTok: Label 'Reject', Locked = true;
        ReleaseLbl: Label 'Release';
        ReopenLbl: Label 'Reopen';
        MakeOrderLbl: Label 'Make Order';
        PostSalesLbl: Label 'Post (Ship and Invoice)';
        PostPurchaseLbl: Label 'Post (Receive and Invoice)';
        SendApprovalLbl: Label 'Send Approval Request';
        CancelApprovalLbl: Label 'Cancel Approval Request';
        ApproveLbl: Label 'Approve';
        RejectLbl: Label 'Reject';
        NoActionsErr: Label 'Business Central has no document actions for %1.', Comment = '%1 = table caption';
        UnknownActionErr: Label '"%1" is not an action Business Central offers for this document.', Comment = '%1 = action name';
        OrderCreatedTxt: Label 'Sales Order %1 created', Comment = '%1 = order number';
        PostedTxt: Label 'Posted';
        ApprovalSentTxt: Label 'Approval request sent';
        ApprovalCancelledTxt: Label 'Approval request cancelled';
        ApprovedTxt: Label 'Approved';
        RejectedTxt: Label 'Rejected';

    procedure SetSpec(NewSpec: JsonObject)
    begin
        Spec := NewSpec;
    end;

    procedure GetResult(): JsonObject
    begin
        exit(Result);
    end;

    /// <summary>The actions Business Central offers this user on the document now.</summary>
    procedure GetActions(ActionSpec: JsonObject): JsonObject
    var
        SalesHeader: Record "Sales Header";
        PurchaseHeader: Record "Purchase Header";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        RecRef: RecordRef;
        ActionList: JsonArray;
        Answer: JsonObject;
    begin
        FindDocument(ActionSpec, RecRef);
        if ApprovalsMgmt.HasOpenApprovalEntriesForCurrentUser(RecRef.RecordId()) then begin
            AddAction(ActionList, ApproveTok, ApproveLbl);
            AddAction(ActionList, RejectTok, RejectLbl);
        end;
        case RecRef.Number() of
            Database::"Sales Header":
                begin
                    RecRef.SetTable(SalesHeader);
                    if RecRef.WritePermission() then
                        AddSalesActions(SalesHeader, ActionList);
                    Answer.Add('status', Format(SalesHeader.Status));
                end;
            Database::"Purchase Header":
                begin
                    RecRef.SetTable(PurchaseHeader);
                    if RecRef.WritePermission() then
                        AddPurchaseActions(PurchaseHeader, ActionList);
                    Answer.Add('status', Format(PurchaseHeader.Status));
                end;
        end;
        Answer.Add('doctype', RecRef.Name());
        Answer.Add('name', DocumentNo(RecRef));
        Answer.Add('actions', ActionList);
        exit(Answer);
    end;

    local procedure AddSalesActions(var SalesHeader: Record "Sales Header"; var ActionList: JsonArray)
    var
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        case SalesHeader.Status of
            SalesHeader.Status::Open:
                // With an approval workflow, release happens through approval (as on the page).
                if ApprovalsMgmt.IsSalesApprovalsWorkflowEnabled(SalesHeader) then
                    AddAction(ActionList, SendApprovalTok, SendApprovalLbl)
                else
                    AddAction(ActionList, ReleaseTok, ReleaseLbl);
            SalesHeader.Status::Released:
                AddAction(ActionList, ReopenTok, ReopenLbl);
            SalesHeader.Status::"Pending Approval":
                if ApprovalsMgmt.CanCancelApprovalForRecord(SalesHeader.RecordId()) then
                    AddAction(ActionList, CancelApprovalTok, CancelApprovalLbl);
        end;
        if SalesHeader.Status = SalesHeader.Status::"Pending Approval" then
            exit;
        case SalesHeader."Document Type" of
            SalesHeader."Document Type"::Quote:
                AddAction(ActionList, MakeOrderTok, MakeOrderLbl);
            SalesHeader."Document Type"::Order:
                AddAction(ActionList, PostTok, PostSalesLbl);
        end;
    end;

    local procedure AddPurchaseActions(var PurchaseHeader: Record "Purchase Header"; var ActionList: JsonArray)
    var
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
    begin
        case PurchaseHeader.Status of
            PurchaseHeader.Status::Open:
                if ApprovalsMgmt.IsPurchaseApprovalsWorkflowEnabled(PurchaseHeader) then
                    AddAction(ActionList, SendApprovalTok, SendApprovalLbl)
                else
                    AddAction(ActionList, ReleaseTok, ReleaseLbl);
            PurchaseHeader.Status::Released:
                AddAction(ActionList, ReopenTok, ReopenLbl);
            PurchaseHeader.Status::"Pending Approval":
                if ApprovalsMgmt.CanCancelApprovalForRecord(PurchaseHeader.RecordId()) then
                    AddAction(ActionList, CancelApprovalTok, CancelApprovalLbl);
        end;
        if PurchaseHeader.Status = PurchaseHeader.Status::"Pending Approval" then
            exit;
        if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Order then
            AddAction(ActionList, PostTok, PostPurchaseLbl);
    end;

    local procedure RunAction(ActionSpec: JsonObject): JsonObject
    var
        RecRef: RecordRef;
        ActionTok: JsonToken;
        ActionName: Text;
        Status: Text;
    begin
        FindDocument(ActionSpec, RecRef);
        if ActionSpec.Get('action', ActionTok) then
            if ActionTok.IsObject() then
                ActionName := Executor().GetText(ActionTok.AsObject(), 'action');
        if not Offered(ActionSpec, ActionName) then
            Error(UnknownActionErr, ActionName);
        case RecRef.Number() of
            Database::"Sales Header":
                Status := RunSalesAction(RecRef, ActionName);
            Database::"Purchase Header":
                Status := RunPurchaseAction(RecRef, ActionName);
        end;
        exit(Done(RecRef, Status));
    end;

    local procedure RunSalesAction(var RecRef: RecordRef; ActionName: Text): Text
    var
        SalesHeader: Record "Sales Header";
        OrderHeader: Record "Sales Header";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        SalesQuoteToOrder: Codeunit "Sales-Quote to Order";
    begin
        RecRef.SetTable(SalesHeader);
        case ActionName of
            ReleaseTok:
                ReleaseSalesDocument.PerformManualRelease(SalesHeader);
            ReopenTok:
                ReleaseSalesDocument.PerformManualReopen(SalesHeader);
            SendApprovalTok:
                begin
                    if ApprovalsMgmt.CheckSalesApprovalPossible(SalesHeader) then
                        ApprovalsMgmt.OnSendSalesDocForApproval(SalesHeader);
                    exit(ApprovalSentTxt);
                end;
            CancelApprovalTok:
                begin
                    ApprovalsMgmt.OnCancelSalesApprovalRequest(SalesHeader);
                    exit(ApprovalCancelledTxt);
                end;
            ApproveTok:
                begin
                    ApprovalsMgmt.ApproveRecordApprovalRequest(SalesHeader.RecordId());
                    exit(ApprovedTxt);
                end;
            RejectTok:
                begin
                    ApprovalsMgmt.RejectRecordApprovalRequest(SalesHeader.RecordId());
                    exit(RejectedTxt);
                end;
            MakeOrderTok:
                begin
                    SalesQuoteToOrder.Run(SalesHeader);
                    SalesQuoteToOrder.GetSalesOrderHeader(OrderHeader);
                    exit(StrSubstNo(OrderCreatedTxt, OrderHeader."No."));
                end;
            PostTok:
                begin
                    SalesHeader.Ship := true;
                    SalesHeader.Invoice := true;
                    Codeunit.Run(Codeunit::"Sales-Post", SalesHeader);
                    exit(PostedTxt);
                end;
        end;
        if SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.") then
            exit(Format(SalesHeader.Status));
    end;

    local procedure RunPurchaseAction(var RecRef: RecordRef; ActionName: Text): Text
    var
        PurchaseHeader: Record "Purchase Header";
        ApprovalsMgmt: Codeunit "Approvals Mgmt.";
        ReleasePurchaseDocument: Codeunit "Release Purchase Document";
    begin
        RecRef.SetTable(PurchaseHeader);
        case ActionName of
            ReleaseTok:
                ReleasePurchaseDocument.PerformManualRelease(PurchaseHeader);
            ReopenTok:
                ReleasePurchaseDocument.PerformManualReopen(PurchaseHeader);
            SendApprovalTok:
                begin
                    if ApprovalsMgmt.CheckPurchaseApprovalPossible(PurchaseHeader) then
                        ApprovalsMgmt.OnSendPurchaseDocForApproval(PurchaseHeader);
                    exit(ApprovalSentTxt);
                end;
            CancelApprovalTok:
                begin
                    ApprovalsMgmt.OnCancelPurchaseApprovalRequest(PurchaseHeader);
                    exit(ApprovalCancelledTxt);
                end;
            ApproveTok:
                begin
                    ApprovalsMgmt.ApproveRecordApprovalRequest(PurchaseHeader.RecordId());
                    exit(ApprovedTxt);
                end;
            RejectTok:
                begin
                    ApprovalsMgmt.RejectRecordApprovalRequest(PurchaseHeader.RecordId());
                    exit(RejectedTxt);
                end;
            PostTok:
                begin
                    PurchaseHeader.Receive := true;
                    PurchaseHeader.Invoice := true;
                    Codeunit.Run(Codeunit::"Purch.-Post", PurchaseHeader);
                    exit(PostedTxt);
                end;
        end;
        if PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.") then
            exit(Format(PurchaseHeader.Status));
    end;

    /// <summary>Only an action Business Central offers this user on the document now runs.</summary>
    local procedure Offered(ActionSpec: JsonObject; ActionName: Text): Boolean
    var
        Answer: JsonObject;
        ActionsTok: JsonToken;
        ItemTok: JsonToken;
    begin
        if ActionName = '' then
            exit(false);
        Answer := GetActions(ActionSpec);
        Answer.Get('actions', ActionsTok);
        foreach ItemTok in ActionsTok.AsArray() do
            if Executor().GetText(ItemTok.AsObject(), 'action') = ActionName then
                exit(true);
        exit(false);
    end;

    local procedure FindDocument(ActionSpec: JsonObject; var RecRef: RecordRef)
    var
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        TableName: Text;
    begin
        TableName := Executor().GetText(ActionSpec, 'doctype');
        if not (TableName in [SalesHeaderTok, PurchaseHeaderTok]) then
            Error(NoActionsErr, TableName);
        Helper.OpenForRead(RecRef, TableName);
        Executor().FindByName(RecRef, ActionSpec);
    end;

    local procedure Done(var RecRef: RecordRef; Status: Text): JsonObject
    var
        Answer: JsonObject;
    begin
        Answer.Add('ok', true);
        Answer.Add('doctype', RecRef.Name());
        Answer.Add('name', DocumentNo(RecRef));
        Answer.Add('status', Status);
        exit(Answer);
    end;

    local procedure DocumentNo(var RecRef: RecordRef): Text
    var
        PKRef: KeyRef;
    begin
        PKRef := RecRef.KeyIndex(1);
        exit(Format(PKRef.FieldIndex(PKRef.FieldCount()).Value()));
    end;

    local procedure AddAction(var ActionList: JsonArray; ActionName: Text; ActionLabel: Text)
    var
        Item: JsonObject;
    begin
        Item.Add('kind', WorkflowKindTok);
        Item.Add('action', ActionName);
        Item.Add('label', ActionLabel);
        ActionList.Add(Item);
    end;

    local procedure Executor(): Codeunit "NVZ Noviz AI Call Executor"
    var
        CallExecutor: Codeunit "NVZ Noviz AI Call Executor";
    begin
        exit(CallExecutor);
    end;
}
