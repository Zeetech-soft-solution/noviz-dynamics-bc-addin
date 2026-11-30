namespace Zeetech.NovizAI;

using Microsoft.Foundation.Attachment;
using System.Automation;
using System.Diagnostics;
using System.Environment.Configuration;
using System.Security.AccessControl;
using System.Text;
using System.Utilities;

/// <summary>
/// A record's notes, activity and attachments, and adding a note to it (call
/// kinds get_activity, get_attachment, add_comment; the relay's
/// modules/documentActivity). Only Business Central's own tables, as the
/// signed-in user, so Business Central's permissions apply exactly as on the
/// page's FactBoxes:
///   - get_activity: the record's Notes (Record Link, type Note), its approval
///     entries, its Change Log entries (when the company logs changes) and its
///     Document Attachments, in the same shape the ERPNext app answers (the
///     relay reads that one shape).
///   - get_attachment: one Document Attachment of that record, its content.
///   - add_comment: a Note on the record (Record Link Management.WriteNote), as
///     the Notes FactBox adds one; run with Codeunit.Run, in its own transaction.
/// Nothing here reads or shapes the answer: the relay does.
/// </summary>
codeunit 73725086 "NVZ Noviz AI Doc Activity"
{
    Access = Internal;

    trigger OnRun()
    begin
        Result := AddComment(RunSpec);
    end;

    var
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        Helper: Codeunit "NVZ Noviz AI Field Helper";
        RunSpec: JsonObject;
        Result: JsonObject;
        MaxEntries: Integer;
        NoTextErr: Label 'An "add_comment" call needs the comment text.';
        NoFileErr: Label 'No file "%1" is attached to %2 %3.', Comment = '%1 = file, %2 = table caption, %3 = record id';
        TooLargeErr: Label 'This file is larger than 3.5 MB, too large to read here; open it in Business Central.';
        ApprovalTxt: Label '%1 (approver %2)', Comment = '%1 = approval status, %2 = approver', Locked = true;

    procedure SetSpec(Spec: JsonObject)
    begin
        RunSpec := Spec;
    end;

    procedure GetResult(): JsonObject
    begin
        exit(Result);
    end;

    /// <summary>The record's notes, approvals, changes and attachments (ERPNext's docinfo shape).</summary>
    procedure GetActivity(Spec: JsonObject) Answer: JsonObject
    var
        RecRef: RecordRef;
        Info: JsonObject;
        AttachmentLogs: JsonArray;
        Attachments: JsonArray;
    begin
        OpenRecord(RecRef, Spec);
        MaxEntries := 200;
        Info.Add('comments', Notes(RecRef));
        Info.Add('workflow_logs', Approvals(RecRef));
        Info.Add('versions', Changes(RecRef));
        ListAttachments(RecRef, Attachments, AttachmentLogs);
        Info.Add('attachments', Attachments);
        Info.Add('attachment_logs', AttachmentLogs);
        Info.Add('communications', EmptyArray());
        Answer.Add('docinfo', Info);
    end;

    /// <summary>One attached file of the record, its content as base64.</summary>
    procedure GetAttachment(Spec: JsonObject) Answer: JsonObject
    var
        DocumentAttachment: Record "Document Attachment";
        TempBlob: Codeunit "Temp Blob";
        Base64: Codeunit "Base64 Convert";
        RecRef: RecordRef;
        OutStr: OutStream;
        InStr: InStream;
        Wanted: Text;
        Found: Boolean;
    begin
        OpenRecord(RecRef, Spec);
        Wanted := Executor.GetText(Spec, 'file');
        FilterAttachments(DocumentAttachment, RecRef);
        if DocumentAttachment.FindSet() then
            repeat
                Found := (Format(DocumentAttachment.ID) = Wanted) or (FileName(DocumentAttachment) = Wanted);
            until Found or (DocumentAttachment.Next() = 0);
        if not Found then
            Error(NoFileErr, Wanted, RecRef.Caption(), Executor.GetText(Spec, 'name'));
        TempBlob.CreateOutStream(OutStr);
        DocumentAttachment."Document Reference ID".ExportStream(OutStr);
        if TempBlob.Length() > 3500000 then
            Error(TooLargeErr);
        TempBlob.CreateInStream(InStr);
        Answer.Add('file', Format(DocumentAttachment.ID));
        Answer.Add('file_name', FileName(DocumentAttachment));
        Answer.Add('content_type', ContentType(DocumentAttachment."File Extension"));
        Answer.Add('size', TempBlob.Length());
        Answer.Add('content_base64', Base64.ToBase64(InStr));
    end;

    /// <summary>A Note on the record, as the Notes FactBox adds one, saved under the user.</summary>
    procedure AddComment(Spec: JsonObject) Answer: JsonObject
    var
        RecordLink: Record "Record Link";
        RecordLinkMgt: Codeunit "Record Link Management";
        RecRef: RecordRef;
        Values: JsonObject;
        Tok: JsonToken;
        NoteText: Text;
    begin
        OpenRecord(RecRef, Spec);
        if Spec.Get('values', Tok) then
            if Tok.IsObject() then
                Values := Tok.AsObject();
        NoteText := Executor.GetText(Values, 'text').Trim();
        if NoteText = '' then
            Error(NoTextErr);
        RecordLink.Init();
        RecordLink."Record ID" := RecRef.RecordId();
        RecordLink.Type := RecordLink.Type::Note;
        RecordLink.Created := CurrentDateTime();
        RecordLink."User ID" := CopyStr(UserId(), 1, MaxStrLen(RecordLink."User ID"));
        RecordLink.Company := CopyStr(CompanyName(), 1, MaxStrLen(RecordLink.Company));
        RecordLink.Description := CopyStr(NoteText, 1, MaxStrLen(RecordLink.Description));
        RecordLink.Insert(true);
        RecordLinkMgt.WriteNote(RecordLink, NoteText);
        RecordLink.Modify(true);
        Answer.Add('ok', true);
        Answer.Add('comment', RecordLink."Link ID");
        Answer.Add('doctype', RecRef.Caption());
        Answer.Add('name', Executor.GetText(Spec, 'name'));
        Answer.Add('by', UserFullName(RecordLink."User ID"));
        Answer.Add('text', NoteText);
    end;

    local procedure OpenRecord(var RecRef: RecordRef; Spec: JsonObject)
    begin
        Helper.OpenForRead(RecRef, Executor.GetText(Spec, 'doctype'));
        Executor.FindByName(RecRef, Spec);
    end;

    local procedure Notes(var RecRef: RecordRef) Rows: JsonArray
    var
        RecordLink: Record "Record Link";
        RecordLinkMgt: Codeunit "Record Link Management";
        Row: JsonObject;
    begin
        RecordLink.SetRange("Record ID", RecRef.RecordId());
        RecordLink.SetRange(Type, RecordLink.Type::Note);
        RecordLink.SetRange(Company, CompanyName());
        RecordLink.SetCurrentKey("Link ID");
        RecordLink.Ascending(false);
        if RecordLink.FindSet() then
            repeat
                RecordLink.CalcFields(Note);
                Clear(Row);
                Row.Add('creation', DateTimeText(RecordLink.Created));
                Row.Add('owner', UserFullName(RecordLink."User ID"));
                Row.Add('content', RecordLinkMgt.ReadNote(RecordLink));
                Rows.Add(Row);
            until (Rows.Count() >= MaxEntries) or (RecordLink.Next() = 0);
    end;

    local procedure Approvals(var RecRef: RecordRef) Rows: JsonArray
    var
        ApprovalEntry: Record "Approval Entry";
        Row: JsonObject;
    begin
        if not ApprovalEntry.ReadPermission() then
            exit;
        ApprovalEntry.SetRange("Record ID to Approve", RecRef.RecordId());
        if ApprovalEntry.FindSet() then
            repeat
                Clear(Row);
                Row.Add('creation', DateTimeText(ApprovalEntry."Last Date-Time Modified"));
                Row.Add('owner', UserFullName(ApprovalEntry."Last Modified By User ID"));
                Row.Add('content', StrSubstNo(ApprovalTxt, Format(ApprovalEntry.Status), ApprovalEntry."Approver ID"));
                Rows.Add(Row);
            until (Rows.Count() >= MaxEntries) or (ApprovalEntry.Next() = 0);
    end;

    local procedure Changes(var RecRef: RecordRef) Rows: JsonArray
    var
        ChangeLogEntry: Record "Change Log Entry";
        Row: JsonObject;
        Data: JsonObject;
        Changed: JsonArray;
        Change: JsonArray;
        DataText: Text;
    begin
        // Only where the company logs changes (Change Log Setup), as BC's own Change Log Entries page.
        if not ChangeLogEntry.ReadPermission() then
            exit;
        ChangeLogEntry.SetRange("Table No.", RecRef.Number());
        ChangeLogEntry.SetRange("Primary Key", CopyStr(RecRef.GetPosition(false), 1, MaxStrLen(ChangeLogEntry."Primary Key")));
        ChangeLogEntry.SetCurrentKey("Entry No.");
        ChangeLogEntry.Ascending(false);
        if ChangeLogEntry.FindSet() then
            repeat
                Clear(Row);
                Clear(Data);
                Clear(Changed);
                Clear(Change);
                Change.Add(FieldCaption(RecRef, ChangeLogEntry."Field No."));
                Change.Add(ChangeLogEntry."Old Value");
                Change.Add(ChangeLogEntry."New Value");
                Changed.Add(Change);
                Data.Add('changed', Changed);
                Data.WriteTo(DataText);
                Row.Add('creation', DateTimeText(ChangeLogEntry."Date and Time"));
                Row.Add('owner', UserFullName(ChangeLogEntry."User ID"));
                Row.Add('data', DataText);
                Rows.Add(Row);
            until (Rows.Count() >= MaxEntries) or (ChangeLogEntry.Next() = 0);
    end;

    local procedure ListAttachments(var RecRef: RecordRef; var Attachments: JsonArray; var Logs: JsonArray)
    var
        DocumentAttachment: Record "Document Attachment";
        Row: JsonObject;
        Log: JsonObject;
    begin
        FilterAttachments(DocumentAttachment, RecRef);
        if DocumentAttachment.FindSet() then
            repeat
                Clear(Row);
                Row.Add('name', Format(DocumentAttachment.ID));
                Row.Add('file_name', FileName(DocumentAttachment));
                Row.Add('file_url', '/document-attachment/' + Format(DocumentAttachment.ID));
                Row.Add('is_private', 1);
                Attachments.Add(Row);
                Clear(Log);
                Log.Add('creation', DateTimeText(DocumentAttachment."Attached Date"));
                Log.Add('owner', AttachedBy(DocumentAttachment));
                Log.Add('comment_type', 'Attachment');
                Log.Add('content', FileName(DocumentAttachment));
                Logs.Add(Log);
            until (Attachments.Count() >= MaxEntries) or (DocumentAttachment.Next() = 0);
    end;

    local procedure FilterAttachments(var DocumentAttachment: Record "Document Attachment"; var RecRef: RecordRef)
    var
        DocumentAttachmentMgmt: Codeunit "Document Attachment Mgmt";
    begin
        // Business Central's own filter for a record's attachments (as its Attachments FactBox).
        DocumentAttachmentMgmt.SetDocumentAttachmentFiltersForRecRef(DocumentAttachment, RecRef);
    end;

    local procedure FileName(DocumentAttachment: Record "Document Attachment"): Text
    begin
        if DocumentAttachment."File Extension" = '' then
            exit(DocumentAttachment."File Name");
        exit(DocumentAttachment."File Name" + '.' + DocumentAttachment."File Extension");
    end;

    local procedure ContentType(Extension: Text): Text
    begin
        case LowerCase(Extension) of
            'pdf':
                exit('application/pdf');
            'png':
                exit('image/png');
            'jpg', 'jpeg':
                exit('image/jpeg');
            'webp':
                exit('image/webp');
            'txt':
                exit('text/plain');
            'csv':
                exit('text/csv');
        end;
        exit('application/octet-stream');
    end;

    local procedure AttachedBy(DocumentAttachment: Record "Document Attachment"): Text
    var
        User: Record User;
    begin
        if User.Get(DocumentAttachment."Attached By") then
            exit(UserFullName(User."User Name"));
        exit('');
    end;

    local procedure UserFullName(UserName: Text): Text
    var
        User: Record User;
    begin
        User.SetRange("User Name", UserName);
        if User.FindFirst() then
            if User."Full Name" <> '' then
                exit(User."Full Name");
        exit(UserName);
    end;

    local procedure FieldCaption(var RecRef: RecordRef; FieldNo: Integer): Text
    begin
        if RecRef.FieldExist(FieldNo) then
            exit(RecRef.Field(FieldNo).Caption());
        exit(Format(FieldNo));
    end;

    local procedure DateTimeText(Value: DateTime): Text
    begin
        if Value = 0DT then
            exit('');
        // As the relay reads it: "yyyy-mm-dd hh:mm:ss".
        exit(Format(Value, 0, '<Year4>-<Month,2>-<Day,2> <Hours24,2>:<Minutes,2>:<Seconds,2>'));
    end;

    local procedure EmptyArray(): JsonArray
    var
        Empty: JsonArray;
    begin
        exit(Empty);
    end;
}
