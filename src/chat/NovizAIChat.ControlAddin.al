namespace Zeetech.NovizAI;

/// <summary>The chat UI shown inside the Noviz AI page (plain JavaScript, no external libraries).</summary>
controladdin "Noviz AI Chat"
{
    Scripts = 'src/controladdin/chat.js';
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

    procedure ShowWelcome(Message: Text);
    procedure AddAgentMessage(Reply: Text; Html: Text);
    procedure AddErrorMessage(Message: Text);
    procedure SetBusy(Busy: Boolean);
}
