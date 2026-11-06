namespace Zeetech.NovizAI;

/// <summary>
/// The company's policy documents (Word or PDF), each for one module or for
/// every module (Common), several per module. Noviz AI splits them into
/// passages and searches them when a task needs the company's policy or
/// procedure. Uploading a file with the same name in the same module
/// replaces it.
/// </summary>
page 73725078 "NVZ Noviz AI Policy Documents"
{
    Caption = 'Noviz AI Policy Documents';
    PageType = List;
    SourceTable = "NVZ Noviz AI Policy Doc Buffer";
    SourceTableView = sorting(Module, "File Name");
    ApplicationArea = All;
    UsageCategory = Administration;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Editable = false;

    layout
    {
        area(Content)
        {
            repeater(Documents)
            {
                field(Module; ModuleCaption(Rec.Module))
                {
                    ApplicationArea = All;
                    Caption = 'Module';
                    ToolTip = 'Specifies the module the document applies to. Common documents apply to every module.';
                }
                field("File Name"; Rec."File Name")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the document.';
                }
                field(Passages; Rec.Passages)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies how many passages Noviz AI made of the document; it searches these when a task needs them.';
                }
                field(Updated; Rec.Updated)
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies when the document was uploaded.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Upload)
            {
                ApplicationArea = All;
                Caption = 'Upload Document';
                Image = Import;
                ToolTip = 'Uploads a Word (.docx) or PDF policy document for a module, or for every module (Common). A file with the same name in the same module is replaced.';

                trigger OnAction()
                begin
                    UploadDocument();
                end;
            }
            action(Remove)
            {
                ApplicationArea = All;
                Caption = 'Remove';
                Image = Delete;
                ToolTip = 'Removes the selected document; Noviz AI no longer uses it.';

                trigger OnAction()
                begin
                    RemoveDocument();
                end;
            }
            action(Refresh)
            {
                ApplicationArea = All;
                Caption = 'Refresh';
                Image = Refresh;
                ToolTip = 'Reloads the list of documents.';

                trigger OnAction()
                begin
                    LoadDocuments(true);
                end;
            }
        }
        area(Promoted)
        {
            actionref(Upload_Promoted; Upload) { }
            actionref(Remove_Promoted; Remove) { }
            actionref(Refresh_Promoted; Refresh) { }
        }
    }

    trigger OnOpenPage()
    begin
        LoadDocuments(true);
    end;

    local procedure LoadDocuments(ShowError: Boolean)
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        DocumentList: JsonArray;
        ItemTok: JsonToken;
        Item: JsonObject;
        EntryNo: Integer;
        ErrorText: Text;
        PassageCount: Integer;
    begin
        Rec.Reset();
        Rec.DeleteAll();
        if not RelayClient.ListPolicyDocuments(DocumentList, ErrorText) then begin
            if ShowError then
                Message(NotLoadedMsg, ErrorText);
            exit;
        end;
        foreach ItemTok in DocumentList do begin
            Item := ItemTok.AsObject();
            EntryNo += 1;
            Rec.Init();
            Rec."Entry No." := EntryNo;
            Rec."Document Id" := CopyStr(Executor.GetText(Item, 'id'), 1, MaxStrLen(Rec."Document Id"));
            Rec."File Name" := CopyStr(Executor.GetText(Item, 'filename'), 1, MaxStrLen(Rec."File Name"));
            Rec.Module := CopyStr(Executor.GetText(Item, 'module'), 1, MaxStrLen(Rec.Module));
            if Evaluate(PassageCount, Executor.GetText(Item, 'passages')) then
                Rec.Passages := PassageCount;
            Rec.Updated := CopyStr(Executor.GetText(Item, 'updated_at').Replace('T', ' '), 1, 16);
            Rec.Insert();
        end;
        if Rec.FindFirst() then;
        CurrPage.Update(false);
    end;

    local procedure UploadDocument()
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        Executor: Codeunit "NVZ Noviz AI Call Executor";
        Document: InStream;
        FileName: Text;
        Choice: Integer;
        ModuleKey: Text;
        Result: JsonObject;
        ErrorText: Text;
    begin
        Choice := StrMenu(ModuleMenuTxt, 1, ChooseModuleTxt);
        if Choice = 0 then
            exit;
        ModuleKey := ModuleKeysTok.Split(',').Get(Choice);
        if not UploadIntoStream(UploadTitleTxt, '', DocumentFilterTxt, FileName, Document) then
            exit;
        if not RelayClient.UploadPolicyDocument(ModuleKey, FileName, Document, Result, ErrorText) then
            Error(NotUploadedErr, FileName, ErrorText);
        Message(UploadedMsg, FileName, ModuleCaption(ModuleKey), Executor.GetText(Result, 'passages'));
        LoadDocuments(false);
    end;

    local procedure RemoveDocument()
    var
        RelayClient: Codeunit "NVZ Noviz AI Relay Client";
        ErrorText: Text;
    begin
        if Rec."Document Id" = '' then
            exit;
        if not Confirm(RemoveQst, false, Rec."File Name", ModuleCaption(Rec.Module)) then
            exit;
        if not RelayClient.RemovePolicyDocument(Rec."Document Id", ErrorText) then
            Error(NotRemovedErr, Rec."File Name", ErrorText);
        LoadDocuments(false);
    end;

    local procedure ModuleCaption(ModuleKey: Text): Text
    var
        Index: Integer;
    begin
        Index := ModuleKeysTok.Split(',').IndexOf(ModuleKey);
        if Index = 0 then
            exit(ModuleKey);
        exit(ModuleMenuTxt.Split(',').Get(Index));
    end;

    var
        // The relay's module keys, in the order of ModuleMenuTxt.
        ModuleKeysTok: Label 'common,selling,buying,accounting,hr,stock,manufacturing,projects,quality,support,assets,crm', Locked = true;
        ModuleMenuTxt: Label 'Common (every module),Selling,Buying,Accounting,HR,Inventory,Manufacturing,Projects,Quality,Service,Fixed Assets,Relationship Management';
        ChooseModuleTxt: Label 'Which module is this document for?';
        UploadTitleTxt: Label 'Upload Policy Document';
        DocumentFilterTxt: Label 'Word or PDF (*.docx;*.pdf)|*.docx;*.pdf', Locked = true;
        UploadedMsg: Label '%1 is uploaded for %2 (%3 passages). Noviz AI uses it when a task needs it.', Comment = '%1 = file name, %2 = module, %3 = number of passages';
        NotUploadedErr: Label '%1 could not be uploaded: %2', Comment = '%1 = file name, %2 = error details';
        NotLoadedMsg: Label 'The documents could not be loaded: %1', Comment = '%1 = error details';
        RemoveQst: Label 'Remove %1 (%2)? Noviz AI will no longer use it.', Comment = '%1 = file name, %2 = module';
        NotRemovedErr: Label '%1 could not be removed: %2', Comment = '%1 = file name, %2 = error details';
}
