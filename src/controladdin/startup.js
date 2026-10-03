// Builds the chat UI and tells Business Central it is ready.
NovizChat.init(document.getElementById("controlAddIn"));
Microsoft.Dynamics.NAV.InvokeExtensibilityMethod("ControlReady", []);
