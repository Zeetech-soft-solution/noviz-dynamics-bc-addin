namespace Zeetech.NovizAI;

using System.Security.AccessControl;
using System.Utilities;

/// <summary>
/// Talks to the Noviz AI relay. One question is one "turn":
///   POST /v1/agent/turn          {prompt, frappe_user, frappe_roles, previous_turn_id}
///   while the reply is {status: "fetch", turnId, request}:
///     run the request inside Business Central (Noviz AI Call Executor)
///     POST /v1/agent/turn/continue {turnId, result}
///   the final reply is {status: "final", reply, html, turnId}
/// A "Show more" button runs POST /v1/agent/turn/next-page {tool, args} with
/// the same fetch loop, without asking the AI again.
/// The relay never connects to Business Central itself: all data access
/// happens here, as the signed-in user. (The field names frappe_user /
/// frappe_roles are the relay's shared protocol names.)
/// </summary>
codeunit 73725075 "NVZ Noviz AI Relay Client"
{
    var
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        NotSetUpErr: Label 'Noviz AI is not set up yet. An administrator must open Noviz AI Setup and enter the Noviz AI key from noviz.in.';
        NotEnabledErr: Label 'Noviz AI is switched off. An administrator can turn it on in Noviz AI Setup.';
        KeyRejectedErr: Label 'The Noviz AI relay did not accept this key. Check the key in your noviz.in account and enter it again.';
        CannotReachErr: Label 'Could not reach the Noviz AI relay. Check that Allow HttpClient Requests is turned on for Noviz AI Agent in Extension Management. Details: %1', Comment = '%1 = error details';
        RelayErr: Label 'The Noviz AI relay returned an error (%1): %2', Comment = '%1 = HTTP status code, %2 = error message';
        BadReplyErr: Label 'The Noviz AI relay sent a reply that could not be read.';
        TooManyStepsErr: Label 'This question needed too many steps. Try asking it in a simpler or narrower way.';
        TurnPathTok: Label '/v1/agent/turn', Locked = true;
        ContinuePathTok: Label '/v1/agent/turn/continue', Locked = true;
        NextPagePathTok: Label '/v1/agent/turn/next-page', Locked = true;
        ChatMenuPathTok: Label '/v1/agent/chat-menu', Locked = true;
        PoliciesPathTok: Label '/v1/agent/policies', Locked = true;
        UsersPathTok: Label '/v1/agent/users', Locked = true;
        PolicyExtractPathTok: Label '/v1/agent/policies/extract', Locked = true;
        KnowledgeDocumentsPathTok: Label '/v1/agent/knowledge/documents', Locked = true;
        DocumentActionsCapabilityTok: Label 'document_actions', Locked = true;
        DocumentActivityCapabilityTok: Label 'document_activity', Locked = true;
        DocumentCommentCapabilityTok: Label 'document_comment', Locked = true;
        NativeAggregateCapabilityTok: Label 'native_aggregate', Locked = true;
        AllGroupsCapabilityTok: Label 'aggregate_all_groups', Locked = true;
        BatchCapabilityTok: Label 'batch', Locked = true;
        FormCapabilityTok: Label 'form', Locked = true;
        MaxRoundTrips: Integer;

    /// <summary>
    /// Asks one question. Returns false with ErrorText when the question could
    /// not be completed; PreviousTurnId carries the conversation forward.
    /// </summary>
    procedure Ask(Prompt: Text; var PreviousTurnId: Text; var ReplyText: Text; var ReplyHtml: Text; var ErrorText: Text): Boolean
    var
        Body: JsonObject;
        Response: JsonObject;
        Roles: JsonArray;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        Executor.ClearLastDocument();

        Body.Add('prompt', Prompt);
        Body.Add('frappe_user', CurrentUserEmail());
        Body.Add('frappe_roles', Roles);
        Body.Add('capabilities', Capabilities());
        if PreviousTurnId <> '' then
            Body.Add('previous_turn_id', PreviousTurnId);
        if not Post(TurnPathTok, Body, Response, ErrorText) then
            exit(false);
        exit(RunTurn(Response, PreviousTurnId, ReplyText, ReplyHtml, ErrorText));
    end;

    /// <summary>
    /// Runs a "Show more" button from a previous answer. The button carries the
    /// exact next call (tool and arguments), so the relay fetches the next page
    /// without asking the AI again: POST /v1/agent/turn/next-page.
    /// </summary>
    procedure NextPage(QueryJson: Text; var PreviousTurnId: Text; var ReplyText: Text; var ReplyHtml: Text; var ErrorText: Text): Boolean
    var
        Query: JsonObject;
        Body: JsonObject;
        Response: JsonObject;
        ArgsTok: JsonToken;
        Roles: JsonArray;
        EmptyArgs: JsonObject;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        if not Query.ReadFrom(QueryJson) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        Executor.ClearLastDocument();
        Body.Add('tool', Executor.GetText(Query, 'tool'));
        if Query.Get('args', ArgsTok) then
            Body.Add('args', ArgsTok)
        else
            Body.Add('args', EmptyArgs);
        Body.Add('frappe_user', CurrentUserEmail());
        Body.Add('frappe_roles', Roles);
        Body.Add('capabilities', Capabilities());
        if not Post(NextPagePathTok, Body, Response, ErrorText) then
            exit(false);
        exit(RunTurn(Response, PreviousTurnId, ReplyText, ReplyHtml, ErrorText));
    end;

    /// <summary>The record the last answer was about (see Noviz AI Call Executor).</summary>
    procedure GetLastDocument(var RecId: RecordId): Boolean
    begin
        exit(Executor.GetLastDocument(RecId));
    end;

    /// <summary>Answers the relay's data requests until it sends the final reply.</summary>
    local procedure RunTurn(var Response: JsonObject; var PreviousTurnId: Text; var ReplyText: Text; var ReplyHtml: Text; var ErrorText: Text): Boolean
    var
        ContinueBody: JsonObject;
        RequestTok: JsonToken;
        RoundTrips: Integer;
        TurnId: Text;
    begin
        MaxRoundTrips := 25;
        while Executor.GetText(Response, 'status') = 'fetch' do begin
            RoundTrips += 1;
            if RoundTrips > MaxRoundTrips then begin
                ErrorText := TooManyStepsErr;
                exit(false);
            end;
            Response.Get('request', RequestTok);
            Clear(ContinueBody);
            ContinueBody.Add('turnId', Executor.GetText(Response, 'turnId'));
            ContinueBody.Add('result', Executor.Execute(RequestTok.AsObject()));
            if not Post(ContinuePathTok, ContinueBody, Response, ErrorText) then
                exit(false);
        end;

        ReplyText := Executor.GetText(Response, 'reply');
        ReplyHtml := Executor.GetText(Response, 'html');
        // A "Show more" page may come back without a turn id; the conversation then continues from the last one.
        TurnId := Executor.GetText(Response, 'turnId');
        if TurnId <> '' then
            PreviousTurnId := TurnId;
        exit(true);
    end;

    /// <summary>Whether Noviz AI can be used now (a key is saved and it is switched on); ErrorText says why not.</summary>
    procedure IsReady(var ErrorText: Text): Boolean
    begin
        exit(CheckSetup(ErrorText));
    end;

    /// <summary>
    /// Checks the saved key with the relay itself (an authenticated read of
    /// this tenant's company policy), so a wrong or expired key shows here,
    /// not at the first question.
    /// </summary>
    procedure TestConnection(var ErrorText: Text): Boolean
    var
        Response: JsonObject;
        StatusCode: Integer;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        if SendGet(PoliciesPathTok, Response, StatusCode, ErrorText) then
            exit(true);
        if StatusCode in [401, 403] then
            ErrorText := KeyRejectedErr;
        exit(false);
    end;

    /// <summary>
    /// Sends the full Company Policy to the relay, as the ERPNext app does on
    /// save. Every module goes, with empty text where there is no row: the
    /// relay keeps what it was last sent per module, so a deleted row must
    /// arrive as empty to stop applying.
    /// </summary>
    procedure SyncPolicies(var ErrorText: Text): Boolean
    var
        Policy: Record "NVZ Noviz AI Module Policy";
        Body: JsonObject;
        Policies: JsonArray;
        Row: JsonObject;
        Response: JsonObject;
        Ordinal: Integer;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        foreach Ordinal in Enum::"NVZ Noviz AI Policy Module".Ordinals() do begin
            if not Policy.Get(Enum::"NVZ Noviz AI Policy Module".FromInteger(Ordinal)) then begin
                Policy.Init();
                Policy.Module := Enum::"NVZ Noviz AI Policy Module".FromInteger(Ordinal);
            end;
            Clear(Row);
            Row.Add('module', Policy.RelayModuleName());
            Row.Add('strict_policy', Policy."Strict Policy");
            Row.Add('warning_policy', Policy."Warning Policy");
            Policies.Add(Row);
        end;
        Body.Add('policies', Policies);
        exit(Post(PoliciesPathTok, Body, Response, ErrorText));
    end;

    /// <summary>
    /// Sends the full Noviz AI Users list to the relay, with the administrator
    /// who saved it. From the first send on, the relay refuses a question from
    /// a user not on the list. A list longer than the subscription allows is
    /// refused, with the relay's message in ErrorText.
    /// </summary>
    procedure SyncUsers(var ErrorText: Text): Boolean
    var
        NovizUser: Record "NVZ Noviz AI User";
        Body: JsonObject;
        Users: JsonArray;
        Response: JsonObject;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        if NovizUser.FindSet() then
            repeat
                Users.Add(RelayUserOf(NovizUser."User Security ID"));
            until NovizUser.Next() = 0;
        Body.Add('users', Users);
        Body.Add('admin_user', CurrentUserEmail());
        exit(Post(UsersPathTok, Body, Response, ErrorText));
    end;

    /// <summary>The id the relay knows a Business Central user by (erp_user): the authentication email, else the contact email, else the user name.</summary>
    procedure RelayUserOf(UserSecId: Guid): Text
    var
        User: Record User;
    begin
        if User.Get(UserSecId) then begin
            if User."Authentication Email" <> '' then
                exit(User."Authentication Email");
            if User."Contact Email" <> '' then
                exit(User."Contact Email");
            exit(User."User Name");
        end;
        exit(UserId());
    end;

    /// <summary>The chat's + menu items from the relay (Approvals, Mail, ...) as a JSON array; '[]' when the relay cannot say.</summary>
    procedure GetChatMenu(): Text
    var
        Setup: Record "NVZ Noviz AI Setup";
        Client: HttpClient;
        RequestHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        ApiKey: SecretText;
        ResponseText: Text;
        Response: JsonObject;
        ItemsTok: JsonToken;
        ItemsText: Text;
        ErrorText: Text;
    begin
        if not CheckSetup(ErrorText) then
            exit('[]');
        Setup.Get();
        Request.Method('GET');
        Request.SetRequestUri(BaseUrl(Setup) + ChatMenuPathTok);
        Setup.GetApiKey(ApiKey);
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));
        Client.Timeout(15000);
        if not Client.Send(Request, Resp) then
            exit('[]');
        if not Resp.IsSuccessStatusCode() then
            exit('[]');
        Resp.Content().ReadAs(ResponseText);
        if not Response.ReadFrom(ResponseText) then
            exit('[]');
        if not Response.Get('items', ItemsTok) then
            exit('[]');
        if not ItemsTok.IsArray() then
            exit('[]');
        ItemsTok.WriteTo(ItemsText);
        exit(ItemsText);
    end;

    /// <summary>
    /// Sends the company's policy document (Word .docx or PDF) to the relay,
    /// which reads its rules and returns them as Company Policy rows
    /// ({module, strict_policy, warning_policy}) for the administrator to
    /// review. The relay stores nothing; the reviewed rows are sent with SyncPolicies.
    /// </summary>
    procedure ExtractPolicies(FileName: Text; Document: InStream; var Policies: JsonArray; var ErrorText: Text): Boolean
    var
        Fields: Dictionary of [Text, Text];
        Response: JsonObject;
        PoliciesTok: JsonToken;
    begin
        if not SendFile(PolicyExtractPathTok, Fields, FileName, Document, Response, ErrorText) then
            exit(false);
        if not Response.Get('policies', PoliciesTok) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        Policies := PoliciesTok.AsArray();
        exit(true);
    end;

    /// <summary>The company's policy documents on the relay: [{id, filename, module, passages, updated_at}].</summary>
    procedure ListPolicyDocuments(var Documents: JsonArray; var ErrorText: Text): Boolean
    var
        Response: JsonObject;
        StatusCode: Integer;
        DocumentsTok: JsonToken;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        if not SendGet(KnowledgeDocumentsPathTok, Response, StatusCode, ErrorText) then
            exit(false);
        if not Response.Get('documents', DocumentsTok) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        Documents := DocumentsTok.AsArray();
        exit(true);
    end;

    /// <summary>
    /// Uploads a policy document (Word .docx or PDF) for one module, or for
    /// every module with ModuleKey 'common'. The relay splits and vectorises
    /// it; the agent searches it when a task needs it. The same file name in
    /// the same module replaces the earlier version.
    /// </summary>
    procedure UploadPolicyDocument(ModuleKey: Text; FileName: Text; Document: InStream; var Result: JsonObject; var ErrorText: Text): Boolean
    var
        Fields: Dictionary of [Text, Text];
    begin
        Fields.Add('module', ModuleKey);
        exit(SendFile(KnowledgeDocumentsPathTok, Fields, FileName, Document, Result, ErrorText));
    end;

    procedure RemovePolicyDocument(DocumentId: Text; var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        Client: HttpClient;
        RequestHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        ApiKey: SecretText;
        ResponseText: Text;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        Setup.Get();
        Request.Method('DELETE');
        Request.SetRequestUri(BaseUrl(Setup) + KnowledgeDocumentsPathTok + '/' + DocumentId);
        Setup.GetApiKey(ApiKey);
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));
        Client.Timeout(30000);
        if not Client.Send(Request, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        if Resp.IsSuccessStatusCode() then
            exit(true);
        Resp.Content().ReadAs(ResponseText);
        ErrorText := RelayErrorMessage(ResponseText);
        exit(false);
    end;

    /// <summary>POSTs multipart/form-data: the user's id, the given fields, then the file. Response is the relay's JSON reply.</summary>
    local procedure SendFile(Path: Text; Fields: Dictionary of [Text, Text]; FileName: Text; Document: InStream; var Response: JsonObject; var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        TempBlob: Codeunit "Temp Blob";
        Client: HttpClient;
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        RequestHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        ApiKey: SecretText;
        Body: OutStream;
        BodyIn: InStream;
        Boundary: Text;
        CrLf: Text[2];
        FieldName: Text;
        ResponseText: Text;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        Setup.Get();
        CrLf[1] := 13;
        CrLf[2] := 10;
        Boundary := DelChr(Format(CreateGuid()), '=', '{}-');

        TempBlob.CreateOutStream(Body);
        Body.WriteText('--' + Boundary + CrLf);
        Body.WriteText('Content-Disposition: form-data; name="erp_user"' + CrLf + CrLf);
        Body.WriteText(CurrentUserEmail() + CrLf);
        foreach FieldName in Fields.Keys() do begin
            Body.WriteText('--' + Boundary + CrLf);
            Body.WriteText('Content-Disposition: form-data; name="' + FieldName + '"' + CrLf + CrLf);
            Body.WriteText(Fields.Get(FieldName) + CrLf);
        end;
        Body.WriteText('--' + Boundary + CrLf);
        Body.WriteText('Content-Disposition: form-data; name="file"; filename="' + DelChr(FileName, '=', '"') + '"' + CrLf);
        Body.WriteText('Content-Type: application/octet-stream' + CrLf + CrLf);
        CopyStream(Body, Document);
        Body.WriteText(CrLf + '--' + Boundary + '--' + CrLf);
        TempBlob.CreateInStream(BodyIn);

        Content.WriteFrom(BodyIn);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'multipart/form-data; boundary=' + Boundary);

        Request.Method('POST');
        Request.SetRequestUri(BaseUrl(Setup) + Path);
        Request.Content(Content);
        Setup.GetApiKey(ApiKey);
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));

        Client.Timeout(300000);
        if not Client.Send(Request, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        Resp.Content().ReadAs(ResponseText);
        if not Resp.IsSuccessStatusCode() then begin
            ErrorText := RelayErrorMessage(ResponseText);
            exit(false);
        end;
        if not Response.ReadFrom(ResponseText) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>What this add-in can run, so the relay offers only those tools (document actions: Noviz AI Doc Workflow).</summary>
    local procedure Capabilities(): JsonArray
    var
        Result: JsonArray;
    begin
        Result.Add(DocumentActionsCapabilityTok);
        // A record's notes, activity and attachments, and a Note added (Noviz AI Doc Activity).
        Result.Add(DocumentActivityCapabilityTok);
        Result.Add(DocumentCommentCapabilityTok);
        // Grouped figures computed by Business Central (Noviz AI Aggregate), every group in one answer, and several reads in one round trip.
        Result.Add(NativeAggregateCapabilityTok);
        Result.Add(AllGroupsCapabilityTok);
        Result.Add(BatchCapabilityTok);
        // A create or update shown as a form from Business Central's own page (Noviz AI Form Reader).
        Result.Add(FormCapabilityTok);
        exit(Result);
    end;

    local procedure SendGet(Path: Text; var Response: JsonObject; var StatusCode: Integer; var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        Client: HttpClient;
        RequestHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        ApiKey: SecretText;
        ResponseText: Text;
    begin
        Setup.Get();
        Request.Method('GET');
        Request.SetRequestUri(BaseUrl(Setup) + Path);
        Setup.GetApiKey(ApiKey);
        Request.GetHeaders(RequestHeaders);
        RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));
        Client.Timeout(15000);
        if not Client.Send(Request, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        StatusCode := Resp.HttpStatusCode();
        Resp.Content().ReadAs(ResponseText);
        if not Resp.IsSuccessStatusCode() then begin
            ErrorText := StrSubstNo(RelayErr, StatusCode, RelayErrorMessage(ResponseText));
            exit(false);
        end;
        if not Response.ReadFrom(ResponseText) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        exit(true);
    end;

    local procedure Post(Path: Text; Body: JsonObject; var Response: JsonObject; var ErrorText: Text): Boolean
    begin
        exit(Send(Path, Body, true, Response, ErrorText));
    end;

    local procedure Send(Path: Text; Body: JsonObject; WithKey: Boolean; var Response: JsonObject; var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        Client: HttpClient;
        Content: HttpContent;
        ContentHeaders: HttpHeaders;
        RequestHeaders: HttpHeaders;
        Request: HttpRequestMessage;
        Resp: HttpResponseMessage;
        ApiKey: SecretText;
        BodyText: Text;
        ResponseText: Text;
    begin
        Setup.Get();

        Body.WriteTo(BodyText);
        Content.WriteFrom(BodyText);
        Content.GetHeaders(ContentHeaders);
        if ContentHeaders.Contains('Content-Type') then
            ContentHeaders.Remove('Content-Type');
        ContentHeaders.Add('Content-Type', 'application/json');

        Request.Method('POST');
        Request.SetRequestUri(BaseUrl(Setup) + Path);
        Request.Content(Content);
        if WithKey then begin
            Setup.GetApiKey(ApiKey);
            Request.GetHeaders(RequestHeaders);
            RequestHeaders.Add('Authorization', SecretStrSubstNo('Bearer %1', ApiKey));
        end;

        Client.Timeout(150000);
        if not Client.Send(Request, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        Resp.Content().ReadAs(ResponseText);
        if not Resp.IsSuccessStatusCode() then begin
            ErrorText := StrSubstNo(RelayErr, Resp.HttpStatusCode(), RelayErrorMessage(ResponseText));
            exit(false);
        end;
        if not Response.ReadFrom(ResponseText) then begin
            ErrorText := BadReplyErr;
            exit(false);
        end;
        exit(true);
    end;

    local procedure CheckSetup(var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
    begin
        if not Setup.Get() then begin
            ErrorText := NotSetUpErr;
            exit(false);
        end;
        if not Setup.HasApiKey() then begin
            ErrorText := NotSetUpErr;
            exit(false);
        end;
        if not Setup.Enabled then begin
            ErrorText := NotEnabledErr;
            exit(false);
        end;
        exit(true);
    end;

    local procedure BaseUrl(Setup: Record "NVZ Noviz AI Setup"): Text
    begin
        if Setup."Relay Base URL" = '' then
            exit(Setup.DefaultRelayUrl());
        exit(Setup."Relay Base URL".TrimEnd('/'));
    end;

    local procedure RelayErrorMessage(ResponseText: Text): Text
    var
        Obj: JsonObject;
        Message: Text;
    begin
        if Obj.ReadFrom(ResponseText) then begin
            Message := Executor.GetText(Obj, 'error');
            if Message <> '' then
                exit(Message);
        end;
        exit(CopyStr(ResponseText, 1, 250));
    end;

    local procedure CurrentUserEmail(): Text
    begin
        exit(RelayUserOf(UserSecurityId()));
    end;
}
