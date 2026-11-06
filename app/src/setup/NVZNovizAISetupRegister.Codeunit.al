namespace Zeetech.NovizAI;

using System.Environment.Configuration;

/// <summary>
/// Makes Noviz AI Setup the extension's setup page: "Set up" on the extension
/// in Extension Management opens it, and it is listed in Manual Setup.
/// </summary>
codeunit 73725082 "NVZ Noviz AI Setup Register"
{
    Access = Internal;

    var
        TitleTxt: Label 'Noviz AI';
        ShortTitleTxt: Label 'Noviz AI';
        DescriptionTxt: Label 'Enter your Noviz AI key, switch Noviz AI on and set your company policy.';
        KeywordsTxt: Label 'Noviz, AI, agent, chat, key';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Guided Experience", 'OnRegisterManualSetup', '', true, true)]
    local procedure RegisterManualSetup()
    var
        GuidedExperience: Codeunit "Guided Experience";
    begin
        GuidedExperience.InsertManualSetup(TitleTxt, ShortTitleTxt, DescriptionTxt, 5, ObjectType::Page, Page::"NVZ Noviz AI Setup", Enum::"Manual Setup Category"::Uncategorized, KeywordsTxt, true);
    end;
}
