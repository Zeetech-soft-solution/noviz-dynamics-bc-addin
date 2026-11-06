namespace Zeetech.NovizAI;

/// <summary>
/// The areas a company policy can apply to. The relay knows them by the
/// names in "NVZ Noviz AI Module Policy".RelayModuleName (the same names
/// the ERPNext app sends), so the order and captions here are free.
/// </summary>
enum 73725075 "NVZ Noviz AI Policy Module"
{
    Extensible = false;

    value(0; Common) { Caption = 'Common (applies to every module)'; }
    value(1; Selling) { Caption = 'Selling'; }
    value(2; Buying) { Caption = 'Buying'; }
    value(3; Accounting) { Caption = 'Accounting'; }
    value(4; HR) { Caption = 'HR'; }
    value(5; Inventory) { Caption = 'Inventory'; }
    value(6; Manufacturing) { Caption = 'Manufacturing'; }
    value(7; Projects) { Caption = 'Projects'; }
    value(8; Quality) { Caption = 'Quality'; }
    value(9; Service) { Caption = 'Service'; }
    value(10; Assets) { Caption = 'Fixed Assets'; }
    value(11; CRM) { Caption = 'Relationship Management'; }
    value(12; Utilities) { Caption = 'Utilities (calculator and charts)'; }
}
