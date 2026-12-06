namespace Zeetech.NovizAI;

/// <summary>
/// The groups of one aggregate call, in memory only, so Business Central
/// sorts them (by the first figure, highest first, or by the group's key).
/// </summary>
table 73725087 "NVZ Noviz AI Group Buffer"
{
    Caption = 'Noviz AI Group Buffer';
    TableType = Temporary;
    DataClassification = SystemMetadata;
    Access = Internal;

    fields
    {
        field(1; "Group Key"; Text[250])
        {
            Caption = 'Group Key';
        }
        // 0: the first figure has a value, 1: it has none (those sort last).
        field(2; "Empty Rank"; Integer)
        {
            Caption = 'Empty Rank';
        }
        // The first figure negated, so ascending order is highest first.
        field(3; "Sort Value"; Decimal)
        {
            Caption = 'Sort Value';
        }
        field(4; "Sort Text"; Text[250])
        {
            Caption = 'Sort Text';
        }
    }

    keys
    {
        key(PK; "Group Key")
        {
            Clustered = true;
        }
        key(ByFigure; "Empty Rank", "Sort Value", "Group Key")
        {
        }
        key(ByText; "Empty Rank", "Sort Text", "Group Key")
        {
        }
    }
}
