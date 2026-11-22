namespace Zeetech.NovizAI;

using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Noviz AI Users: the Business Central users who may use Noviz AI. One list
/// per environment, like the key. Business Central holds the rows; the relay
/// gets the full list whenever an administrator saves it (POST /v1/agent/users),
/// as in the ERPNext app, and from then on refuses a question from anyone not
/// on it. A list longer than the subscription allows is refused by the relay.
/// What a user may read or change still follows their own permission sets.
/// </summary>
table 73725078 "NVZ Noviz AI User"
{
    Caption = 'Noviz AI User';
    DataClassification = EndUserIdentifiableInformation;
    DataPerCompany = false;
    LookupPageId = "NVZ Noviz AI Users";
    DrillDownPageId = "NVZ Noviz AI Users";

    fields
    {
        field(1; "User Security ID"; Guid)
        {
            Caption = 'User Security ID';
            DataClassification = EndUserPseudonymousIdentifiers;
            TableRelation = User."User Security ID";
            NotBlank = true;

            trigger OnValidate()
            begin
                UpdateUser();
            end;
        }
        field(2; "User Name"; Code[50])
        {
            Caption = 'User Name';
            DataClassification = EndUserIdentifiableInformation;

            trigger OnValidate()
            var
                User: Record User;
            begin
                User.SetRange("User Name", "User Name");
                User.FindFirst();
                Validate("User Security ID", User."User Security ID");
            end;

            trigger OnLookup()
            var
                User: Record User;
            begin
                if Page.RunModal(Page::Users, User) = Action::LookupOK then
                    Validate("User Security ID", User."User Security ID");
            end;
        }
        field(3; "Noviz AI User ID"; Text[250])
        {
            Caption = 'Email';
            DataClassification = EndUserIdentifiableInformation;
            Editable = false;
        }
    }

    keys
    {
        key(PK; "User Security ID")
        {
            Clustered = true;
        }
    }

    local procedure UpdateUser()
    var
        User: Record User;
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
    begin
        User.Get("User Security ID");
        "User Name" := User."User Name";
        "Noviz AI User ID" := CopyStr(RelayClient.RelayUserOf("User Security ID"), 1, MaxStrLen("Noviz AI User ID"));
    end;
}
