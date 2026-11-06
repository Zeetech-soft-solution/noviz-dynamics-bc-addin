namespace Zeetech.NovizAI;

/// <summary>
/// The company's policy documents as the relay lists them, for the Policy
/// Documents page. Temporary: the documents live with Noviz AI (split into
/// passages and searched by the agent), not in Business Central.
/// </summary>
table 73725077 "NVZ Noviz AI Policy Doc Buffer"
{
    Caption = 'Noviz AI Policy Document';
    TableType = Temporary;
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
        }
        field(2; "Document Id"; Text[50])
        {
            Caption = 'Document Id';
        }
        field(3; "File Name"; Text[250])
        {
            Caption = 'File Name';
        }
        field(4; Module; Text[50])
        {
            Caption = 'Module';
        }
        field(5; Passages; Integer)
        {
            Caption = 'Passages';
        }
        field(6; Updated; Text[50])
        {
            Caption = 'Updated';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(ByModule; Module, "File Name")
        {
        }
    }
}
