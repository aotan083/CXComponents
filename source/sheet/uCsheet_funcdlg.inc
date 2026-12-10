{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet の一部（{$I} で取り込む。単独ではコンパイルしない）。
  関数の挿入の画面（設計書 7.4.5）：関数の説明のデータ・関数を探す・画面。 }

{$I uCsheet_funchelp.inc}

var
  CsRecentFuncs: array of string;      // 最近使用した関数（先頭が新しい）

function CsFuncHelpCount: Integer;
begin
  Result := Length(CsFuncHelpData);
end;

function CsFuncHelp(AIndex: Integer): TCsFuncHelp;
begin
  Result := CsFuncHelpData[AIndex];
end;

function CsFuncHelpIndex(const AName: string): Integer;
var
  I: Integer;
  U: string;
begin
  U := UpperCase(Trim(AName));
  for I := 0 to High(CsFuncHelpData) do
    if CsFuncHelpData[I].Name = U then Exit(I);
  Result := -1;
end;

function CsFuncSyntax(AIndex: Integer): string;
begin
  Result := CsFuncHelpData[AIndex].Name + '(' + CsFuncHelpData[AIndex].Args + ')';
end;

function CsFuncCategoryCount: Integer;
begin
  Result := Length(CsFuncCatNames);
end;

function CsFuncCategoryName(AIndex: Integer): string;
begin
  Result := CsFuncCatNames[AIndex];
end;

procedure CsInitRecentFuncs;
const
  First: array[0..9] of string = ('SUM', 'AVERAGE', 'IF', 'COUNT', 'MAX', 'MIN', 'SUMIF', 'VLOOKUP', 'ROUND', 'TODAY');
var
  I: Integer;
begin
  if Length(CsRecentFuncs) > 0 then Exit;
  SetLength(CsRecentFuncs, Length(First));
  for I := 0 to High(First) do CsRecentFuncs[I] := First[I];
end;

procedure CsUseFunction(const AName: string);
var
  I, J: Integer;
  U: string;
begin
  I := CsFuncHelpIndex(AName);
  if I < 0 then Exit;
  U := CsFuncHelpData[I].Name;
  CsInitRecentFuncs;
  for J := 0 to High(CsRecentFuncs) do
    if CsRecentFuncs[J] = U then
    begin
      Delete(CsRecentFuncs, J, 1);
      Break;
    end;
  Insert(U, CsRecentFuncs, 0);
  if Length(CsRecentFuncs) > 10 then SetLength(CsRecentFuncs, 10);
end;

procedure CsFindFunctions(const AQuery: string; ACat: Integer; AList: TStrings);
var
  Words: array of string;
  Buckets: array[0..3] of TStringList;
  I, J, K: Integer;
  H: TCsFuncHelp;
  Q, Hay: string;
  Ok: Boolean;
begin
  AList.BeginUpdate;
  try
    AList.Clear;
    if ACat = -2 then
    begin
      CsInitRecentFuncs;
      for I := 0 to High(CsRecentFuncs) do AList.Add(CsRecentFuncs[I]);
      Exit;
    end;
    { 語に分ける（全角の空白も区切り。英字は大文字にそろえる） }
    Q := UTF8UpperCase(StringReplace(Trim(AQuery), '　', ' ', [rfReplaceAll]));
    Words := nil;
    for Hay in Q.Split([' ']) do
      if Hay <> '' then Insert(Hay, Words, Length(Words));
    CsInitRecentFuncs;
    for K := 0 to 3 do Buckets[K] := TStringList.Create;
    try
      for I := 0 to High(CsFuncHelpData) do
      begin
        H := CsFuncHelpData[I];
        if (ACat >= 0) and (H.Cat <> ACat) then Continue;
        if Length(Words) = 0 then
        begin
          Buckets[0].Add(H.Name);
          Continue;
        end;
        Hay := UTF8UpperCase(H.Name + ' ' + H.Args + ' ' + H.Desc);
        Ok := True;
        for J := 0 to High(Words) do
          if Pos(Words[J], Hay) = 0 then begin Ok := False; Break; end;
        if not Ok then Continue;
        if H.Name = Words[0] then K := 0
        else if Pos(Words[0], H.Name) = 1 then K := 1
        else if Pos(Words[0], H.Name) > 0 then K := 2
        else K := 3;
        if K < 3 then Buckets[K].Add(H.Name)
        else
        begin
          { 説明だけに当たったもの：最近使用した関数が先、次に言葉が説明の前の方にあるもの }
          J := 1;
          for Q in CsRecentFuncs do
            if Q = H.Name then begin J := 0; Break; end;
          Buckets[3].Add(Format('%d%.4d%s=%s', [J, Pos(Words[0], UTF8UpperCase(H.Desc)), H.Name, H.Name]));
        end;
      end;
      Buckets[3].Sort;
      for J := 0 to Buckets[3].Count - 1 do Buckets[3][J] := Buckets[3].ValueFromIndex[J];
      for K := 0 to 3 do AList.AddStrings(Buckets[K]);
    finally
      for K := 0 to 3 do Buckets[K].Free;
    end;
  finally
    AList.EndUpdate;
  end;
end;

{ =====================  関数の挿入の画面  ===================== }

constructor TCsFunctionDialog.CreateFor(ASheet: TCsheet);

  function Sc(V: Integer): Integer;
  begin
    Result := CsScaleUI(V);
  end;

  function Lbl(const ACap: string; X, Y, W: Integer): TLabel;
  begin
    Result := TLabel.Create(Self);
    Result.Parent := Self;
    Result.Caption := ACap;
    Result.AutoSize := False;
    Result.SetBounds(Sc(X), Sc(Y), Sc(W), Sc(20));
  end;

var
  I: Integer;
begin
  inherited CreateNew(nil);
  Caption := rsInsertFunction;
  BorderStyle := bsDialog;
  Position := poMainFormCenter;
  ClientWidth := Sc(480);
  Lbl(rsSearchForAFunction, 8, 8, 300);
  FEdSearch := TEdit.Create(Self);
  FEdSearch.Parent := Self;
  FEdSearch.SetBounds(Sc(8), Sc(28), Sc(360), Sc(26));
  FEdSearch.TextHint := rsTypeWhatYouWantToDo;
  FEdSearch.OnKeyDown := @SearchKeyDown;
  FBtnSearch := TButton.Create(Self);
  FBtnSearch.Parent := Self;
  FBtnSearch.Caption := rsGo;
  FBtnSearch.SetBounds(Sc(376), Sc(27), Sc(96), Sc(28));
  FBtnSearch.OnClick := @SearchClick;
  Lbl(rsCategory2, 8, 66, 110);
  FCbCat := TComboBox.Create(Self);
  FCbCat.Parent := Self;
  FCbCat.Style := csDropDownList;
  FCbCat.SetBounds(Sc(120), Sc(62), Sc(248), Sc(26));
  FCbCat.Items.Add(rsMostRecentlyUsed);
  FCbCat.Items.Add(rsAll3);
  for I := 0 to CsFuncCategoryCount - 1 do FCbCat.Items.Add(CsFuncCategoryName(I));
  FCbCat.OnChange := @CatChange;
  Lbl(rsSelectAFunction, 8, 96, 300);
  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.SetBounds(Sc(8), Sc(116), Sc(464), Sc(180));
  FList.OnClick := @ListClick;
  FList.OnDblClick := @ListDblClick;
  FLblSyntax := Lbl('', 8, 304, 464);
  FLblSyntax.Font.Style := [fsBold];
  FLblDesc := Lbl('', 8, 328, 464);
  FLblDesc.WordWrap := True;
  FLblDesc.Height := Sc(40);
  FLblEx := Lbl('', 8, 372, 464);
  FLblEx.Font.Color := clGrayText;
  FButtons := TButtonPanel.Create(Self);
  FButtons.Parent := Self;
  FButtons.ShowButtons := [pbOK, pbCancel];
  FButtons.OKButton.Caption := 'OK';
  FButtons.CancelButton.Caption := rsCancel;
  ClientHeight := Sc(400) + FButtons.Height;
  SetCategory(0);
  ActiveControl := FEdSearch;
end;

procedure TCsFunctionDialog.SetCategory(AIndex: Integer);
begin
  AIndex := EnsureRange(AIndex, 0, FCbCat.Items.Count - 1);
  FCbCat.ItemIndex := AIndex;
  CsFindFunctions('', AIndex - 2, FList.Items);
  if FList.Count > 0 then FList.ItemIndex := 0 else FList.ItemIndex := -1;
  ShowInfo;
end;

procedure TCsFunctionDialog.Search(const AText: string);
begin
  FEdSearch.Text := AText;
  if Trim(AText) = '' then
  begin
    SetCategory(FCbCat.ItemIndex);
    Exit;
  end;
  { 探すときは、全部の分類から }
  FCbCat.ItemIndex := 1;
  CsFindFunctions(AText, -1, FList.Items);
  if FList.Count > 0 then FList.ItemIndex := 0 else FList.ItemIndex := -1;
  ShowInfo;
end;

procedure TCsFunctionDialog.SelectName(const AName: string);
var
  I: Integer;
begin
  I := FList.Items.IndexOf(UpperCase(AName));
  if I < 0 then
  begin
    SetCategory(1);
    I := FList.Items.IndexOf(UpperCase(AName));
  end;
  FList.ItemIndex := I;
  ShowInfo;
end;

function TCsFunctionDialog.SelectedName: string;
begin
  if (FList.ItemIndex >= 0) and (FList.ItemIndex < FList.Count) then Result := FList.Items[FList.ItemIndex] else Result := '';
end;

procedure TCsFunctionDialog.ShowInfo;
var
  I: Integer;
  H: TCsFuncHelp;
begin
  I := CsFuncHelpIndex(SelectedName);
  if I < 0 then
  begin
    FLblSyntax.Caption := '';
    if (FList.Count = 0) and (Trim(FEdSearch.Text) <> '') then
      FLblDesc.Caption := rsNoFunctionsFoundTryOtherWords
    else FLblDesc.Caption := '';
    FLblEx.Caption := '';
    FButtons.OKButton.Enabled := False;
    Exit;
  end;
  H := CsFuncHelp(I);
  FLblSyntax.Caption := CsFuncSyntax(I);
  FLblDesc.Caption := H.Desc;
  if H.Ex <> '' then FLblEx.Caption := rsExample + H.Ex else FLblEx.Caption := '';
  FButtons.OKButton.Enabled := True;
end;

procedure TCsFunctionDialog.SearchClick(Sender: TObject);
begin
  Search(FEdSearch.Text);
end;

procedure TCsFunctionDialog.SearchKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    Search(FEdSearch.Text);
  end;
end;

procedure TCsFunctionDialog.CatChange(Sender: TObject);
begin
  FEdSearch.Text := '';
  SetCategory(FCbCat.ItemIndex);
end;

procedure TCsFunctionDialog.ListClick(Sender: TObject);
begin
  ShowInfo;
end;

procedure TCsFunctionDialog.ListDblClick(Sender: TObject);
begin
  if SelectedName <> '' then ModalResult := mrOK;
end;
