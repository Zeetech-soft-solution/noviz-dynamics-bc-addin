namespace Zeetech.NovizAI;

using System.Security.AccessControl;
using System.Text;
using System.Utilities;

/// <summary>
/// Support tickets for Noviz support, raised from the chat's Support view.
/// The relay's /v1/support passes them on to Noviz support: the same calls as
/// in every Noviz AI app. This codeunit sends the Noviz AI key, the signed-in
/// user (X-ERP-User, as every question names its user) and their full name;
/// the relay files the ticket under the company the key belongs to. A refusal
/// comes back in the relay's own words. Nothing is kept in Business Central.
/// Answers are JSON text for the chat page; a picture comes back as base64.
/// </summary>
codeunit 73725085 "NVZ Noviz AI Support"
{
    Access = Internal;

    var
        NotSetUpErr: Label 'Noviz AI is not set up yet. An administrator must open Noviz AI Setup and enter the Noviz AI key from noviz.in.';
        CannotReachErr: Label 'Noviz support could not be reached just now. Please try again. Details: %1', Comment = '%1 = error details';
        RefusedErr: Label 'Noviz support could not take this request.';
        NotAPictureErr: Label 'Only pictures can be attached (PNG, JPEG or WebP).';
        TooLargeErr: Label 'The picture is empty or too large (5 MB at most).';
        NoSuchErr: Label 'No such ticket.';
        SupportPathTok: Label '/v1/support', Locked = true;
        TicketsPathTok: Label '/tickets', Locked = true;
        PngTok: Label 'image/png', Locked = true;
        JpegTok: Label 'image/jpeg', Locked = true;
        WebpTok: Label 'image/webp', Locked = true;
        PictureMaxBytes: Integer;

    /// <summary>The signed-in user's tickets, newest first: {"tickets": [...]}.</summary>
    procedure ListTickets(var Answer: Text; var ErrorText: Text): Boolean
    begin
        exit(SendJson('GET', TicketsPathTok, '', Answer, ErrorText));
    end;

    /// <summary>A new ticket: {"ticket": {...}}. Pictures are added one by one with AddPicture.</summary>
    procedure RaiseTicket(Subject: Text; Description: Text; var Answer: Text; var ErrorText: Text): Boolean
    var
        Body: JsonObject;
        BodyText: Text;
    begin
        Body.Add('subject', Subject);
        Body.Add('description', Description);
        Body.WriteTo(BodyText);
        exit(SendJson('POST', TicketsPathTok, BodyText, Answer, ErrorText));
    end;

    /// <summary>One ticket with its pictures, status and Noviz support's solution: {"ticket": {...}}.</summary>
    procedure GetTicket(TicketId: Text; var Answer: Text; var ErrorText: Text): Boolean
    begin
        if not IsId(TicketId) then begin
            ErrorText := NoSuchErr;
            exit(false);
        end;
        exit(SendJson('GET', TicketsPathTok + '/' + TicketId, '', Answer, ErrorText));
    end;

    /// <summary>One picture (PNG, JPEG or WebP, 5 MB at most), sent as base64 by the chat page.</summary>
    procedure AddPicture(TicketId: Text; PictureBase64: Text; ContentType: Text; var Answer: Text; var ErrorText: Text): Boolean
    var
        TempBlob: Codeunit "Temp Blob";
        Base64Convert: Codeunit "Base64 Convert";
        OutStr: OutStream;
        InStr: InStream;
    begin
        if not IsId(TicketId) then begin
            ErrorText := NoSuchErr;
            exit(false);
        end;
        if not IsPictureType(ContentType) then begin
            ErrorText := NotAPictureErr;
            exit(false);
        end;
        TempBlob.CreateOutStream(OutStr);
        Base64Convert.FromBase64(PictureBase64, OutStr);
        PictureMaxBytes := 5 * 1024 * 1024;
        if (TempBlob.Length() = 0) or (TempBlob.Length() > PictureMaxBytes) then begin
            ErrorText := TooLargeErr;
            exit(false);
        end;
        TempBlob.CreateInStream(InStr);
        exit(SendPicture(TicketsPathTok + '/' + TicketId + '/attachments', InStr, ContentType, Answer, ErrorText));
    end;

    /// <summary>One picture of the user's ticket, as base64 with its type, for the chat page to show.</summary>
    procedure GetPicture(TicketId: Text; AttachmentId: Text; var PictureBase64: Text; var ContentType: Text; var ErrorText: Text): Boolean
    var
        Base64Convert: Codeunit "Base64 Convert";
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        InStr: InStream;
    begin
        if not (IsId(TicketId) and IsId(AttachmentId)) then begin
            ErrorText := NoSuchErr;
            exit(false);
        end;
        if not NewRequest('GET', TicketsPathTok + '/' + TicketId + '/attachments/' + AttachmentId, Request, ErrorText) then
            exit(false);
        if not Run(Request, Resp, ErrorText) then
            exit(false);
        ContentType := HeaderValue(Resp, 'Content-Type');
        if not IsPictureType(ContentType) then begin
            ErrorText := NoSuchErr;
            exit(false);
        end;
        Resp.Content().ReadAs(InStr);
        PictureBase64 := Base64Convert.ToBase64(InStr);
        exit(true);
    end;

    local procedure SendJson(Method: Text; Path: Text; BodyText: Text; var Answer: Text; var ErrorText: Text): Boolean
    var
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
    begin
        if not NewRequest(Method, Path, Request, ErrorText) then
            exit(false);
        if Method = 'POST' then begin
            Content.WriteFrom(BodyText);
            Content.GetHeaders(ContentHeaders);
            if ContentHeaders.Contains('Content-Type') then
                ContentHeaders.Remove('Content-Type');
            ContentHeaders.Add('Content-Type', 'application/json');
            Request.Content(Content);
        end;
        if not Run(Request, Resp, ErrorText) then
            exit(false);
        Resp.Content().ReadAs(Answer);
        exit(true);
    end;

    local procedure SendPicture(Path: Text; Picture: InStream; ContentType: Text; var Answer: Text; var ErrorText: Text): Boolean
    var
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
    begin
        if not NewRequest('POST', Path, Request, ErrorText) then
            exit(false);
        Content.WriteFrom(Picture);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', ContentType);
        Request.Content(Content);
        if not Run(Request, Resp, ErrorText) then
            exit(false);
        Resp.Content().ReadAs(Answer);
        exit(true);
    end;

    local procedure NewRequest(Method: Text; Path: Text; var Request: HttpRequestMessage; var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        Uri: Codeunit Uri;
        RequestHeaders: HttpHeaders;
        ApiKey: SecretText;
    begin
        if not Setup.Get() then begin
            ErrorText := NotSetUpErr;
            exit(false);
        end;
        if not Setup.HasApiKey() then begin
            ErrorText := NotSetUpErr;
            exit(false);
        end;
        Request.Method(Method);
        Request.SetRequestUri(BaseUrl(Setup) + SupportPathTok + Path);
        Setup.GetApiKey(ApiKey);
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));
        RequestHeaders.Add('X-ERP-User', RelayClient.RelayUserOf(UserSecurityId()));
        RequestHeaders.Add('X-ERP-User-Name', Uri.EscapeDataString(CurrentUserFullName()));
        exit(true);
    end;

    local procedure Run(var Request: HttpRequestMessage; var Resp: HttpResponseMessage; var ErrorText: Text): Boolean
    var
        Client: HttpClient;
        ResponseText: Text;
    begin
        Client.Timeout(30000);
        if not Client.Send(Request, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        if Resp.IsSuccessStatusCode() then
            exit(true);
        Resp.Content().ReadAs(ResponseText);
        ErrorText := ErrorMessageOf(ResponseText);
        exit(false);
    end;

    /// <summary>The relay's own words: {"error": {"code", "message"}} or {"error": "..."}.</summary>
    local procedure ErrorMessageOf(ResponseText: Text): Text
    var
        Obj: JsonObject;
        ErrorToken: JsonToken;
        MessageToken: JsonToken;
    begin
        if Obj.ReadFrom(ResponseText) then
            if Obj.Get('error', ErrorToken) then begin
                if ErrorToken.IsObject() then
                    if ErrorToken.AsObject().Get('message', MessageToken) then
                        if MessageToken.IsValue() then
                            exit(MessageToken.AsValue().AsText());
                if ErrorToken.IsValue() then
                    exit(ErrorToken.AsValue().AsText());
            end;
        exit(RefusedErr);
    end;

    local procedure HeaderValue(var Resp: HttpResponseMessage; Name: Text): Text
    var
        Headers: HttpHeaders;
        Values: array[1] of Text;
    begin
        Resp.Content().GetHeaders(Headers);
        if not Headers.Contains(Name) then
            exit('');
        Headers.GetValues(Name, Values);
        exit(Values[1].Split(';').Get(1).Trim());
    end;

    local procedure IsPictureType(ContentType: Text): Boolean
    begin
        exit(ContentType in [PngTok, JpegTok, WebpTok]);
    end;

    local procedure IsId(Value: Text): Boolean
    begin
        exit((StrLen(Value) = 36) and (Value.Split('-').Count() = 5));
    end;

    local procedure CurrentUserFullName(): Text
    var
        User: Record User;
    begin
        if User.Get(UserSecurityId()) then
            if User."Full Name" <> '' then
                exit(User."Full Name");
        exit(UserId());
    end;

    local procedure BaseUrl(Setup: Record "NVZ Noviz AI Setup"): Text
    begin
        if Setup."Relay Base URL" = '' then
            exit(Setup.DefaultRelayUrl());
        exit(Setup."Relay Base URL".TrimEnd('/'));
    end;
}
