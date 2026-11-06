namespace Zeetech.NovizAI;

using System.Azure.Identity;
using System.Environment;
using System.Security.AccessControl;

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
        NotSetUpErr: Label 'Noviz AI is not activated yet. An administrator must open Noviz AI Setup and choose Activate.';
        NoKeyInReplyErr: Label 'The Noviz AI relay accepted the registration but sent no key. Contact Noviz AI support.';
        NotEnabledErr: Label 'Noviz AI is switched off for this company. Turn it on in Noviz AI Setup.';
        CannotReachErr: Label 'Could not reach the Noviz AI relay. Check that Allow HttpClient Requests is turned on for Noviz AI Agent in Extension Management. Details: %1', Comment = '%1 = error details';
        RelayErr: Label 'The Noviz AI relay returned an error (%1): %2', Comment = '%1 = HTTP status code, %2 = error message';
        BadReplyErr: Label 'The Noviz AI relay sent a reply that could not be read.';
        TooManyStepsErr: Label 'This question needed too many steps. Try asking it in a simpler or narrower way.';
        TurnPathTok: Label '/v1/agent/turn', Locked = true;
        ContinuePathTok: Label '/v1/agent/turn/continue', Locked = true;
        NextPagePathTok: Label '/v1/agent/turn/next-page', Locked = true;
        ChatMenuPathTok: Label '/v1/agent/chat-menu', Locked = true;
        HealthPathTok: Label '/health', Locked = true;
        RegisterPathTok: Label '/bc/register', Locked = true;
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

    /// <summary>
    /// Registers this Business Central environment with the Noviz AI relay and
    /// saves the relay key it returns. Customers buy Noviz AI on AppSource, so
    /// there is no key to type in: this runs once, when an administrator
    /// activates Noviz AI. An environment that already has a key keeps it.
    /// </summary>
    procedure Register(var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        AzureADTenant: Codeunit "Azure AD Tenant";
        EnvironmentInformation: Codeunit "Environment Information";
        Body: JsonObject;
        Response: JsonObject;
        ApiKey: Text;
    begin
        Setup.GetOrCreate();
        if Setup.HasApiKey() then
            exit(true);
        Body.Add('aad_tenant_id', AzureADTenant.GetAadTenantId());
        Body.Add('environment', EnvironmentInformation.GetEnvironmentName());
        Body.Add('company_name', CompanyName());
        Body.Add('admin_email', CurrentUserEmail());
        if not Send(RegisterPathTok, Body, false, Response, ErrorText) then
            exit(false);
        ApiKey := Executor.GetText(Response, 'api_key');
        if ApiKey = '' then begin
            ErrorText := NoKeyInReplyErr;
            exit(false);
        end;
        Setup.SetApiKey(ApiKey);
        exit(true);
    end;

    procedure TestConnection(var ErrorText: Text): Boolean
    var
        Setup: Record "NVZ Noviz AI Setup";
        Client: HttpClient;
        Resp: HttpResponseMessage;
    begin
        if not CheckSetup(ErrorText) then
            exit(false);
        Setup.Get();
        if not Client.Get(BaseUrl(Setup) + HealthPathTok, Resp) then begin
            ErrorText := StrSubstNo(CannotReachErr, GetLastErrorText());
            exit(false);
        end;
        if not Resp.IsSuccessStatusCode() then begin
            ErrorText := StrSubstNo(RelayErr, Resp.HttpStatusCode(), Resp.ReasonPhrase());
            exit(false);
        end;
        exit(true);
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
    var
        User: Record User;
    begin
        if User.Get(UserSecurityId()) then begin
            if User."Authentication Email" <> '' then
                exit(User."Authentication Email");
            if User."Contact Email" <> '' then
                exit(User."Contact Email");
        end;
        exit(UserId());
    end;
}
