namespace Zeetech.NovizAI;

/// <summary>The chat UI shown inside the Noviz AI page (plain JavaScript, no external libraries).</summary>
controladdin "NVZ Noviz AI Chat"
{
    Scripts = 'src/controladdin/support.js', 'src/controladdin/chat.js';
    StyleSheets = 'src/controladdin/chat.css';
    StartupScript = 'src/controladdin/startup.js';

    RequestedHeight = 640;
    MinimumHeight = 420;
    VerticalStretch = true;
    VerticalShrink = true;
    HorizontalStretch = true;
    HorizontalShrink = true;

    /// <summary>The UI is loaded and ready.</summary>
    event ControlReady();
    /// <summary>The user sent a question (or clicked a suggested next step).</summary>
    event SendPrompt(Prompt: Text);
    /// <summary>The user clicked "Show more": the button's exact next call ({tool, args} as JSON).</summary>
    event NextPage(Query: Text);
    /// <summary>The user started a new conversation.</summary>
    event NewConversation();
    /// <summary>Download PDF under a single-record answer.</summary>
    event DownloadDocument(DocumentKey: Integer);
    /// <summary>Download as PDF under a report: the report's spec from the relay, as JSON.</summary>
    event DownloadReport(ReportSpec: Text);
    /// <summary>Open in Business Central under a single-record answer.</summary>
    event OpenDocument(DocumentKey: Integer);

    /// <summary>Support: the user's tickets (answered with SupportResult).</summary>
    event SupportList(RequestId: Integer);
    /// <summary>Support: raise a ticket.</summary>
    event SupportRaise(RequestId: Integer; Subject: Text; Description: Text);
    /// <summary>Support: one ticket with its pictures and solution.</summary>
    event SupportGet(RequestId: Integer; TicketId: Text);
    /// <summary>Support: add one picture (base64) to a ticket.</summary>
    event SupportAddPicture(RequestId: Integer; TicketId: Text; PictureBase64: Text; ContentType: Text);
    /// <summary>Support: one picture of a ticket, to show it.</summary>
    event SupportPicture(RequestId: Integer; TicketId: Text; AttachmentId: Text);

    procedure ShowWelcome(Message: Text);
    procedure AddAgentMessage(Reply: Text; Html: Text);
    procedure AddErrorMessage(Message: Text);
    procedure SetBusy(Busy: Boolean);
    /// <summary>The + menu items from the relay (JSON array of {id, label, prompt} or {id, label, empty}).</summary>
    procedure SetChatMenu(ItemsJson: Text);
    /// <summary>Adds Download PDF (when the record prints as a document) and Open in Business Central under the last answer.</summary>
    procedure AddDocumentActions(DocumentKey: Integer; CanDownloadPdf: Boolean);
    /// <summary>The answer to a Support request: Payload is the relay's JSON, or the error message when Ok is false.</summary>
    procedure SupportResult(RequestId: Integer; Ok: Boolean; Payload: Text);
}
