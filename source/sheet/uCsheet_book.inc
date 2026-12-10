{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  TCsheetBook・色の一覧・TCsBinder・ミニツールバー・ボタン列（設計書 7.2〜7.4・10 章） }

{ =====================  TCsheetBook（設計書 10章）  ===================== }

constructor TCsheetBook.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  SetBounds(0, 0, 640, 420);
  FSheets := Classes.TList.Create;
  FParts := Classes.TList.Create;
  FActive := -1;
  FZoom := 100;
  FUseBuiltIn := True;
  FShowToolbar := True;
  FShowFormulaBar := True;
  FShowTabs := True;
  FShowStatusBar := True;
  NewSheetObject.SheetName := 'Sheet1';
  SetActiveIndex(0);
  BuildBuiltIn;
end;

destructor TCsheetBook.Destroy;
var
  I: Integer;
  P: TCsPartBase;
begin
  for I := 0 to FSheets.Count - 1 do
    if TCsheet(FSheets[I]).FGroup = Self then
    begin
      TCsheet(FSheets[I]).FGroup := nil;
      if not (csDestroying in TCsheet(FSheets[I]).ComponentState) then TCsheet(FSheets[I]).RemoveListener(@SheetListener);
    end;
  FFind.Free;
  { つないだ部品が、あとから自分を外しに来ないように }
  while FParts.Count > 0 do
  begin
    P := TCsPartBase(FParts[FParts.Count - 1]);
    P.FBook := nil;
    { 見ているシートも手放す（このあと inherited Destroy でシートが消えるが、部品には知らせが来ないので） }
    if (P.FBound <> nil) and (FSheets.IndexOf(P.FBound) >= 0) then
    begin
      if not (csDestroying in P.FBound.ComponentState) then P.FBound.RemoveListener(@P.SheetNotify);
      P.FBound := nil;
    end;
    FParts.Delete(FParts.Count - 1);
  end;
  FParts.Free;
  FreeAndNil(FSheets);      // 所有しているシートは、inherited Destroy が消す（そのとき Notification が来るので、nil にしておく）
  if FDom <> nil then FDom.Disposing := True;
  inherited Destroy;
  FreeAndNil(FDom);
end;

procedure TCsheetBook.Notification(AComponent: TComponent; Operation: TOperation);
var
  I: Integer;
begin
  inherited Notification(AComponent, Operation);
  if Operation = opRemove then
  begin
    if AComponent = FToolbar then FToolbar := nil;
    if AComponent = FFormulaBar then FFormulaBar := nil;
    if AComponent = FSheetTabs then FSheetTabs := nil;
    if AComponent = FStatusBar then FStatusBar := nil;
    { シートのグループ：外から置かれたシートが、先になくなったとき }
    if (AComponent is TCsheet) and (FSheets <> nil) and (FSheets.IndexOf(AComponent) >= 0) then
    begin
      if AComponent = FHost then FHost := nil;
      I := FSheets.IndexOf(AComponent);
      FSheets.Delete(I);
      if FActive = I then FActive := -1 else if I < FActive then Dec(FActive);
      if (FSheets.Count > 0) and (FActive < 0) then SetActiveIndex(0);
    end;
  end;
end;

procedure TCsheetBook.RegisterPart(APart: TCsPartBase);
begin
  if FParts.IndexOf(APart) < 0 then FParts.Add(APart);
end;

procedure TCsheetBook.UnregisterPart(APart: TCsPartBase);
begin
  FParts.Remove(APart);
end;

procedure TCsheetBook.NotifyParts(AKind: TCsBookNotify; AIndex, AIndex2: Integer);
var
  I: Integer;
  L: array of TCsPartBase;
begin
  SetLength(L, FParts.Count);
  for I := 0 to FParts.Count - 1 do L[I] := TCsPartBase(FParts[I]);
  for I := 0 to High(L) do L[I].HandleBookNotify(AKind, AIndex, AIndex2);
end;

{ 全部入り：ボタン列・数式バー・タブ・状態バーを、内側に作る }
procedure TCsheetBook.BuildBuiltIn;
begin
  if not FUseBuiltIn or (FFormulaBar <> nil) then Exit;
  { 状態バー（いちばん下）・タブ（その上）・数式バー・ボタン列（いちばん上）。
    LCL は、同じ向き（上・下）の部品を、Top の順に並べる（Top が同じときだけ、作った順）ので、Top を決めておく }
  FStatusBar := TCsStatusBar.Create(Self);
  FStatusBar.Parent := Self;
  FStatusBar.Top := 2000;
  FStatusBar.Visible := FShowStatusBar;
  FSheetTabs := TCsSheetTabs.Create(Self);
  FSheetTabs.Parent := Self;
  FSheetTabs.Top := 1000;
  FSheetTabs.Visible := FShowTabs;
  FFormulaBar := TCsFormulaBar.Create(Self);
  FFormulaBar.Parent := Self;
  FFormulaBar.Top := 500;
  FFormulaBar.Visible := FShowFormulaBar;
  FToolbar := TCsheetToolbar.Create(Self);
  FToolbar.Parent := Self;
  FToolbar.Top := 0;
  FToolbar.Visible := FShowToolbar;
  FStatusBar.Book := Self;
  FSheetTabs.Book := Self;
  FFormulaBar.Book := Self;
  FToolbar.Book := Self;
  ReAlign;
end;

procedure TCsheetBook.FreeBuiltIn;
begin
  FreeAndNil(FToolbar);
  FreeAndNil(FFormulaBar);
  FreeAndNil(FSheetTabs);
  FreeAndNil(FStatusBar);
end;

procedure TCsheetBook.SetUseBuiltIn(AValue: Boolean);
begin
  if FUseBuiltIn = AValue then Exit;
  FUseBuiltIn := AValue;
  if AValue then BuildBuiltIn else FreeBuiltIn;
end;

{ シートのグループ：外から置かれたシート AHost を、1 枚目として、受け入れる（自分で作った最初のシートは、捨てる） }
procedure TCsheetBook.AttachHost(AHost: TCsheet);
var
  Sh: TCsheet;
  HadDom: Boolean;
begin
  while FSheets.Count > 0 do
  begin
    Sh := TCsheet(FSheets[0]);
    FSheets.Delete(0);
    Sh.Free;
  end;
  FActive := -1;
  HadDom := AHost.FData.OwnBook <> nil;
  if HadDom then
  begin
    AHost.FData.Book := nil;
    FreeAndNil(AHost.FData.OwnBook);
  end;
  FHost := AHost;
  FSheets.Add(AHost);
  AHost.FGroup := Self;
  AHost.AddListener(@SheetListener);
  AHost.FreeNotification(Self);
  if AHost.SheetName = '' then AHost.SheetName := 'Sheet1';
  FZoom := AHost.ZoomPercent;
  FActive := 0;
  if HadDom then EnsureDomain;
end;

{ シートのグループで足すシートを、1 枚目と同じ見た目にする }
procedure TCsheetBook.CopyLook(ASource, ADest: TCsheet);
begin
  ADest.Align := ASource.Align;
  ADest.Anchors := ASource.Anchors;
  ADest.BoundsRect := ASource.BoundsRect;
  ADest.BorderSpacing.Assign(ASource.BorderSpacing);
  ADest.Constraints.Assign(ASource.Constraints);
  ADest.BorderStyle := ASource.BorderStyle;
  ADest.ScrollBars := ASource.ScrollBars;
  ADest.Color := ASource.Color;
  if not ASource.ParentFont then ADest.Font.Assign(ASource.Font);
  ADest.TabStop := ASource.TabStop;
  ADest.SheetRowCount := ASource.SheetRowCount;
  ADest.SheetColCount := ASource.SheetColCount;
  ADest.DefaultColWidth := ASource.DefaultColWidth;
  ADest.DefaultRowHeight := ASource.DefaultRowHeight;
  ADest.ShowHeaders := ASource.ShowHeaders;
  ADest.ShowGridLines := ASource.ShowGridLines;
  ADest.GridLineColor := ASource.GridLineColor;
  ADest.ReadOnly := ASource.ReadOnly;
  ADest.EnterMoves := ASource.EnterMoves;
  ADest.UndoLimit := ASource.UndoLimit;
  ADest.MiniBar := ASource.MiniBar;
  ADest.CellMenu := ASource.CellMenu;
  ADest.HeaderMenu := ASource.HeaderMenu;
  ADest.AutoFitMaxWidth := ASource.AutoFitMaxWidth;
  ADest.PopupMenu := ASource.PopupMenu;
end;

function TCsheetBook.NewSheetObject: TCsheet;
begin
  Result := TCsheet.Create(Self);
  Result.Visible := False;                 // 親に付ける前に隠す（付けた直後の、並べる前の大きさで、一瞬見えてしまう）
  if FHost <> nil then
  begin
    { シートのグループ：1 枚目と同じ場所・見た目に、重ねて置く（見せるのは、今のシートだけ） }
    Result.Parent := FHost.Parent;
    CopyLook(FHost, Result);
    Result.FGroup := Self;
  end
  else
  begin
    Result.Parent := Self;
    Result.Align := alClient;
  end;
  Result.ZoomPercent := FZoom;
  Result.AddListener(@SheetListener);
  FSheets.Add(Result);
  if FDom <> nil then Result.JoinDomain(FDom);
end;

{ シートからの通知：アプリ向けに、Book のイベントへ回す。ズームと検索は、Book が受ける }
procedure TCsheetBook.SheetListener(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
begin
  case AKind of
    nkSelection: if Assigned(FOnSelectionChange) then FOnSelectionChange(Self, ASheet);
    nkChanged: if Assigned(FOnCellsChanged) then FOnCellsChanged(Self, ASheet);
    nkRange: if Assigned(FOnRangeChanged) then FOnRangeChanged(Self, ASheet, ASheet.LastChangedRange);
    nkBeginEdit: if Assigned(FOnEditBegin) then FOnEditBegin(Self, ASheet);
    nkEndEdit: if Assigned(FOnEditEnd) then FOnEditEnd(Self, ASheet);
    nkZoom: if not FSyncing then SetZoom(ASheet.ZoomPercent);
    nkFind: if ASheet = ActiveSheet then ShowFindDialog(AFlag);
  end;
end;

function TCsheetBook.GetCount: Integer;
begin
  Result := FSheets.Count;
end;

function TCsheetBook.GetSheet(AIndex: Integer): TCsheet;
begin
  if (AIndex < 0) or (AIndex >= FSheets.Count) then raise ECsRef.Create(rsSheetIndexIsOutOfRange);
  Result := TCsheet(FSheets[AIndex]);
end;

function TCsheetBook.GetActiveSheet: TCsheet;
begin
  Result := Sheets[FActive];
end;

function TCsheetBook.GetTabBar: TCTabBar;
begin
  if FSheetTabs <> nil then Result := FSheetTabs.TabBar else Result := nil;
end;

function TCsheetBook.IndexOfName(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to FSheets.Count - 1 do
    if UTF8LowerCase(TCsheet(FSheets[I]).SheetName) = UTF8LowerCase(AName) then
    begin
      Result := I;
      Exit;
    end;
  Result := -1;
end;

function TCsheetBook.ByName(const AName: string): TCsheet;
var
  I: Integer;
begin
  I := IndexOfName(AName);
  if I < 0 then Result := nil else Result := TCsheet(FSheets[I]);
end;

{ シート名の決まり（設計書 10.1・18.5）：1〜31 文字・\ / ? * [ ] : は使えない・最初と最後に ' は付けない }
function TCsheetBook.IsValidSheetName(const AName: string): Boolean;
begin
  Result := CsIsValidSheetName(AName);
end;

{ 同じ名前（大文字小文字を区別しない）があれば、(2)・(3)… を付ける }
function TCsheetBook.UniqueName(const ABase: string; AExceptIndex: Integer): string;
var
  N, I: Integer;
  Sfx: string;
  B: string;
begin
  Result := ABase;
  I := IndexOfName(Result);
  if (I < 0) or (I = AExceptIndex) then Exit;
  N := 2;
  repeat
    Sfx := ' (' + IntToStr(N) + ')';
    B := ABase;
    while UTF8Length(B) + Length(Sfx) > 31 do B := UTF8Copy(B, 1, UTF8Length(B) - 1);
    Result := B + Sfx;
    I := IndexOfName(Result);
    Inc(N);
  until (I < 0) or (I = AExceptIndex);
end;

function TCsheetBook.AddSheet(const AName: string): TCsheet;
var
  N: Integer;
  Nm: string;
begin
  if AName = '' then
  begin
    N := FSheets.Count + 1;
    while IndexOfName('Sheet' + IntToStr(N)) >= 0 do Inc(N);
    Nm := 'Sheet' + IntToStr(N);
  end
  else
  begin
    if not IsValidSheetName(AName) then raise ECsRef.Create(rsInvalidSheetName);
    Nm := UniqueName(AName, -1);
  end;
  Result := NewSheetObject;
  Result.SheetName := Nm;
  if FDom <> nil then FDom.Engine.Calculate;       // 足したシートの名前で、未解決の式が解ける
  NotifyParts(bnAdded, FSheets.Count - 1);
  if Assigned(FOnSheetAdded) then FOnSheetAdded(Self, FSheets.Count - 1);
end;

procedure TCsheetBook.BusyBegin(ASave: Boolean);
begin
  FBusy := True;
  FBusySave := ASave;
  FBusyCur := 0;
  FBusyTotal := 0;
  NotifyParts(bnBusyBegin, Ord(ASave), 0);
  if Assigned(FOnProgress) then FOnProgress(Self, ASave, psBegin, 0, 0);
end;

procedure TCsheetBook.BusyStep(ACurrent, ATotal: Integer);
begin
  if not FBusy then Exit;
  FBusyCur := ACurrent;
  FBusyTotal := ATotal;
  NotifyParts(bnBusyStep, ACurrent, ATotal);
  if Assigned(FOnProgress) then FOnProgress(Self, FBusySave, psStep, ACurrent, ATotal);
end;

procedure TCsheetBook.BusyEnd;
begin
  if not FBusy then Exit;
  FBusy := False;
  NotifyParts(bnBusyEnd, 0, 0);
  if Assigned(FOnProgress) then FOnProgress(Self, FBusySave, psEnd, FBusyCur, FBusyTotal);
end;

function TCsheetBook.StepSheet(ADir: Integer): Boolean;
var
  I: Integer;
begin
  Result := False;
  if ADir = 0 then Exit;
  I := FActive + ADir;
  while (I >= 0) and (I < FSheets.Count) do
  begin
    if TCsheet(FSheets[I]).Data.Visibility = svVisible then
    begin
      ActiveIndex := I;
      Exit(FActive = I);
    end;
    Inc(I, ADir);
  end;
end;

procedure TCsheetBook.SetActiveIndex(AValue: Integer);
var
  Old: TCsheet;
begin
  if (AValue < 0) or (AValue >= FSheets.Count) then Exit;
  { 段階 F9：非表示のシートには移らない（近い表示のシートへ。表示のシートがなければ、表示にする） }
  if TCsheet(FSheets[AValue]).Data.Visibility <> svVisible then
  begin
    if NearestVisible(AValue) >= 0 then AValue := NearestVisible(AValue)
    else
    begin
      TCsheet(FSheets[AValue]).Data.Visibility := svVisible;
      NotifyParts(bnVisibility, AValue);
    end;
  end;
  if AValue = FActive then Exit;
  if FActive >= 0 then
  begin
    Old := TCsheet(FSheets[FActive]);
    { 入力中なら、元のシートのセルに確定してから切り替える。確定できなければ、切り替えない }
    if Old.Editing and not Old.CommitEdit then Exit;
    Old.Visible := False;
  end;
  FActive := AValue;
  TCsheet(FSheets[FActive]).Visible := True;
  NotifyParts(bnActive, FActive);
  if not (csDesigning in ComponentState) then
    if TCsheet(FSheets[FActive]).InputControl.CanFocus and HandleAllocated and Showing then
      TCsheet(FSheets[FActive]).InputControl.SetFocus;
  if Assigned(FOnActiveSheetChange) then FOnActiveSheetChange(Self);
end;

{ ---------- 段階 F9：非表示のシート ---------- }

function TCsheetBook.SheetVisibility(AIndex: Integer): TCsSheetVisibility;
begin
  if (AIndex < 0) or (AIndex >= FSheets.Count) then raise ECsRef.Create(rsSheetIndexIsOutOfRange);
  Result := TCsheet(FSheets[AIndex]).Data.Visibility;
end;

function TCsheetBook.VisibleSheetCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FSheets.Count - 1 do
    if TCsheet(FSheets[I]).Data.Visibility = svVisible then Inc(Result);
end;

{ AIndex に近い、表示のシート（右を先に探す）。なければ -1 }
function TCsheetBook.NearestVisible(AIndex: Integer): Integer;
var
  D: Integer;
begin
  for D := 0 to FSheets.Count - 1 do
  begin
    if (AIndex + D < FSheets.Count) and (AIndex + D >= 0) and (TCsheet(FSheets[AIndex + D]).Data.Visibility = svVisible) then Exit(AIndex + D);
    if (AIndex - D >= 0) and (AIndex - D < FSheets.Count) and (TCsheet(FSheets[AIndex - D]).Data.Visibility = svVisible) then Exit(AIndex - D);
  end;
  Result := -1;
end;

{ シートを隠す。表示のシートが 1 枚だけなら、隠せない（False）。アクティブなら、近いシートに移る }
function TCsheetBook.HideSheet(AIndex: Integer; AVeryHidden: Boolean): Boolean;
var
  Sh: TCsheet;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FSheets.Count) then Exit;
  Sh := TCsheet(FSheets[AIndex]);
  if (Sh.Data.Visibility = svVisible) and (VisibleSheetCount <= 1) then Exit;
  if AIndex = FActive then
  begin
    if Sh.Editing and not Sh.CommitEdit then Exit;
  end;
  if AVeryHidden then Sh.Data.Visibility := svVeryHidden else Sh.Data.Visibility := svHidden;
  Sh.Modified := True;
  NotifyParts(bnVisibility, AIndex);
  if AIndex = FActive then SetActiveIndex(NearestVisible(AIndex));
  Result := True;
end;

{ 隠したシートを表示にする（アクティブにはしない） }
function TCsheetBook.UnhideSheet(AIndex: Integer): Boolean;
var
  Sh: TCsheet;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FSheets.Count) then Exit;
  Sh := TCsheet(FSheets[AIndex]);
  if Sh.Data.Visibility = svVisible then Exit;
  Sh.Data.Visibility := svVisible;
  Sh.Modified := True;
  NotifyParts(bnVisibility, AIndex);
  Result := True;
end;

{ 再表示の画面：非表示のシート（とても非表示を除く）から選んで、表示にして、アクティブにする。AAsk は、画面を出すシート }
function TCsheetBook.UnhideSheetAsk(AAsk: TCsheet): Boolean;
var
  L: TStringList;
  I, K: Integer;
begin
  Result := False;
  L := TStringList.Create;
  try
    for I := 0 to FSheets.Count - 1 do
      if TCsheet(FSheets[I]).Data.Visibility = svHidden then L.AddObject(TCsheet(FSheets[I]).SheetName, TObject(PtrInt(I)));
    if L.Count = 0 then Exit;
    K := 0;
    if AAsk = nil then AAsk := ActiveSheet;
    if (AAsk = nil) or not AAsk.AskUnhideSheet(L, K) or (K < 0) or (K >= L.Count) then Exit;
    I := PtrInt(L.Objects[K]);
    UnhideSheet(I);
    SetActiveIndex(I);
    Result := True;
  finally
    L.Free;
  end;
end;

{ 読み込みのあと：シートのタブの表示を合わせる。表示のシートがなければ、初めのシートを表示にする }
procedure TCsheetBook.SyncVisibility;
begin
  if (FSheets.Count > 0) and (VisibleSheetCount = 0) then TCsheet(FSheets[0]).Data.Visibility := svVisible;
  NotifyParts(bnVisibility, -1);
end;

{ ---------- 段階 F9：ブックの保護（シートの構成） ---------- }

function TCsheetBook.BookProtected: Boolean;
begin
  Result := (FDom <> nil) and FDom.LockStructure;
end;

function TCsheetBook.BookPasswordHash: string;
begin
  Result := '';
  if BookProtected then Result := FDom.BookHash;
end;

function TCsheetBook.ProtectBook(const APassword: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if BookProtected then Exit;
  EnsureDomain;
  FDom.LockStructure := True;
  FDom.BookHash := CsPasswordHash(APassword);
  for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).Modified := True;
  NotifyParts(bnVisibility, -1);
  Result := True;
end;

function TCsheetBook.UnprotectBook(const APassword: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if not BookProtected then Exit;
  if not CsPasswordOk(FDom.BookHash, APassword) then Exit;
  FDom.LockStructure := False;
  FDom.BookHash := '';
  for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).Modified := True;
  NotifyParts(bnVisibility, -1);
  Result := True;
end;

{ 保護していなければ、パスワードを聞いて保護する。していれば、（パスワードがあれば聞いて）解除する }
function TCsheetBook.ProtectBookAsk(AAsk: TCsheet): Boolean;
var
  Pw, Pw2: string;
begin
  Result := False;
  if AAsk = nil then AAsk := ActiveSheet;
  if AAsk = nil then Exit;
  Pw := '';
  if BookProtected then
  begin
    if (FDom.BookHash <> '') and not AAsk.AskPassword(rsUnprotectWorkbook, Pw) then Exit;
    Result := UnprotectBook(Pw);
    if not Result then AAsk.Notice(rsThePasswordYouSuppliedIsNot);
  end
  else
  begin
    if not AAsk.AskPassword(rsProtectWorkbookPasswordIsOptional, Pw) then Exit;
    if Pw <> '' then
    begin
      Pw2 := '';
      if not AAsk.AskPassword(rsConfirmPassword, Pw2) then Exit;
      if Pw2 <> Pw then
      begin
        AAsk.Notice(rsTheConfirmationPasswordDoesNot);
        Exit;
      end;
    end;
    Result := ProtectBook(Pw);
  end;
end;

function TCsheetBook.DeleteSheet(AIndex: Integer): Boolean;
var
  DelEdit: TCsfEdit;
  Sh: TCsheet;
  WasActive: Boolean;
  I: Integer;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FSheets.Count) or (FSheets.Count <= 1) then Exit;
  if (FHost <> nil) and (TCsheet(FSheets[AIndex]) = FHost) then Exit;      // デザイナで置いたシートは、消さない（フォームの部品なので）
  { 表示のシートの最後の 1 枚は、消さない（読み込みの途中は、入れ替えるので除く） }
  if (FNoRewrite = 0) and (TCsheet(FSheets[AIndex]).Data.Visibility = svVisible) and (VisibleSheetCount <= 1) then Exit;
  WasActive := AIndex = FActive;
  Sh := TCsheet(FSheets[AIndex]);
  if WasActive and Sh.Editing then Sh.CancelEdit;
  if (FDom <> nil) and (FNoRewrite = 0) then
  begin
    DelEdit := Default(TCsfEdit);
    DelEdit.Kind := ekDeleteSheet;
    DelEdit.Sheet := Sh.SheetName;
    ApplyEdit(DelEdit);
  end;
  { つないだ部品が、シートを手放してから、消す }
  for I := 0 to FParts.Count - 1 do TCsPartBase(FParts[I]).ForgetSheet(Sh);
  FSheets.Delete(AIndex);
  Sh.Free;
  if WasActive then FActive := -1 else if AIndex < FActive then Dec(FActive);
  NotifyParts(bnDeleted, AIndex);
  if WasActive then SetActiveIndex(Min(AIndex, FSheets.Count - 1))
  else NotifyParts(bnActive, FActive);
  if Assigned(FOnSheetDeleted) then FOnSheetDeleted(Self, AIndex);
  Result := True;
end;

procedure TCsheetBook.MoveSheet(AFrom, ATo: Integer);
var
  Act: TCsheet;
begin
  if (AFrom < 0) or (AFrom >= FSheets.Count) or (ATo < 0) or (ATo >= FSheets.Count) then
    raise ECsRef.Create(rsSheetIndexIsOutOfRange);
  if AFrom = ATo then Exit;
  Act := ActiveSheet;
  FSheets.Move(AFrom, ATo);
  FActive := FSheets.IndexOf(Act);
  NotifyParts(bnMoved, AFrom, ATo);
end;

procedure TCsheetBook.SheetMovedByTab(AFrom, ATo: Integer);
var
  Act: TCsheet;
begin
  Act := ActiveSheet;
  FSheets.Move(AFrom, ATo);
  FActive := FSheets.IndexOf(Act);
end;

function TCsheetBook.RenameSheet(AIndex: Integer; const AName: string): Boolean;
var
  Nm: string;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FSheets.Count) then Exit;
  if not IsValidSheetName(AName) then Exit;
  Nm := UniqueName(AName, AIndex);
  RenameRewrite(AIndex, Nm);
  NotifyParts(bnRenamed, AIndex);
  if Assigned(FOnSheetRenamed) then FOnSheetRenamed(Self, AIndex);
  Result := True;
end;

procedure TCsheetBook.SheetRenamedByTab(AIndex: Integer; const AName: string);
begin
  if (AIndex < 0) or (AIndex >= FSheets.Count) then Exit;
  RenameRewrite(AIndex, AName);
  if Assigned(FOnSheetRenamed) then FOnSheetRenamed(Self, AIndex);
end;

function TCsheetBook.ConfirmDelete(AIndex: Integer): Boolean;
begin
  Result := True;
  if Assigned(FOnConfirmDelete) then FOnConfirmDelete(Self, AIndex, Result)
  else if TCsheet(FSheets[AIndex]).CellCount > 0 then
    Result := MessageDlg(rsDeleteThisSheetThisCannotBe,
      mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

{ ---------- 拡大率・表示 ---------- }

procedure TCsheetBook.SetZoom(AValue: Integer);
var
  I: Integer;
begin
  AValue := EnsureRange(AValue, 10, 400);
  if AValue = FZoom then Exit;
  FZoom := AValue;
  FSyncing := True;
  try
    for I := 0 to FSheets.Count - 1 do TCsheet(FSheets[I]).ZoomPercent := FZoom;
  finally
    FSyncing := False;
  end;
  NotifyParts(bnZoom);
end;

procedure TCsheetBook.SetShowToolbar(AValue: Boolean);
begin
  FShowToolbar := AValue;
  if FToolbar <> nil then FToolbar.Visible := AValue;
end;

procedure TCsheetBook.SetShowFormulaBar(AValue: Boolean);
begin
  FShowFormulaBar := AValue;
  if FFormulaBar <> nil then FFormulaBar.Visible := AValue;
end;

procedure TCsheetBook.SetShowTabs(AValue: Boolean);
begin
  FShowTabs := AValue;
  if FSheetTabs <> nil then FSheetTabs.Visible := AValue;
end;

procedure TCsheetBook.SetShowStatusBar(AValue: Boolean);
begin
  FShowStatusBar := AValue;
  if FStatusBar <> nil then FStatusBar.Visible := AValue;
end;

{ ---------- 数式バー・状態バー（全部入りのとき） ---------- }

function TCsheetBook.NameBoxText: string;
begin
  if FFormulaBar <> nil then Result := FFormulaBar.NameBoxText else Result := '';
end;

function TCsheetBook.FormulaText: string;
begin
  if FFormulaBar <> nil then Result := FFormulaBar.FormulaText else Result := '';
end;

function TCsheetBook.StatsText: string;
begin
  if FStatusBar <> nil then Result := FStatusBar.StatsText else Result := '';
end;

function TCsheetBook.StateText: string;
begin
  if FStatusBar <> nil then Result := FStatusBar.StateText else Result := '';
end;

function TCsheetBook.GoToRef(const ARef: string): Boolean;
begin
  if FFormulaBar <> nil then Result := FFormulaBar.GoToRef(ARef)
  else Result := CsGoToRef(ActiveSheet, ARef);
end;

procedure TCsheetBook.CommitFormulaBar;
begin
  if FFormulaBar <> nil then FFormulaBar.CommitFormulaBar;
end;

procedure TCsheetBook.CancelFormulaBar;
begin
  if FFormulaBar <> nil then FFormulaBar.CancelFormulaBar;
end;

procedure TCsheetBook.SetFormulaBarText(const AText: string);
begin
  if FFormulaBar <> nil then FFormulaBar.SetFormulaBarText(AText);
end;

{ ---------- 検索 ---------- }

function TCsheetBook.FindNextWrap(const AText: string; AOptions: TCsFindOptions): Boolean;
begin
  Result := ActiveSheet.FindNext(AText, AOptions);
  if not Result then Result := ActiveSheet.Find(AText, AOptions, Point(0, 0));
end;

procedure TCsheetBook.ShowFindDialog(AReplace: Boolean);
begin
  if FFind = nil then FFind := TCsFindDialog.CreateFor(Self);
  FFind.Open('', AReplace);
end;

{ =====================  色の一覧（設計書 7.3）  ===================== }

var
  CsRecentColors: array[0..9] of TColor;
  CsRecentCount: Integer;

const
  { 標準の色（Excel の並び：濃い赤・赤・オレンジ・黄・薄い緑・緑・薄い青・青・濃い青・紫） }
  CsStdColors: array[0..9] of TColor = ($0000C0, $0000FF, $00C0FF, $00FFFF, $50D092, $50B000, $F0B000, $C07000, $602000, $A03070);
  { テーマの色（白・黒・薄い灰色・青灰色・青・オレンジ・灰色・金・水色・緑） }
  CsThemeBase: array[0..9] of TColor = ($FFFFFF, $000000, $E7E6E6, $6A5444, $C47244, $317DED, $A5A5A5, $00C0FF, $D59B5B, $47AD70);

{ 濃淡：正は明るく（白へ APct %）、負は暗く（黒へ -APct %） }
function CsTint(AColor: TColor; APct: Integer): TColor;
var
  R, G, B: Integer;
begin
  AColor := ColorToRGB(AColor);
  R := Red(AColor); G := Green(AColor); B := Blue(AColor);
  if APct > 0 then
  begin
    R := R + (255 - R) * APct div 100; G := G + (255 - G) * APct div 100; B := B + (255 - B) * APct div 100;
  end
  else if APct < 0 then
  begin
    R := R * (100 + APct) div 100; G := G * (100 + APct) div 100; B := B * (100 + APct) div 100;
  end;
  Result := RGBToColor(R, G, B);
end;

function CsThemeColor(ACol, ARow: Integer): TColor;
const
  { 濃淡の段（Excel と同じ考え：白は暗く、黒は明るく、薄い灰色は大きく暗く、ほかは明るく 3 段・暗く 2 段） }
  TWhite: array[1..5] of Integer = (-5, -15, -25, -35, -50);
  TBlack: array[1..5] of Integer = (50, 35, 25, 15, 5);
  TLight: array[1..5] of Integer = (-10, -25, -50, -75, -90);
  TOther: array[1..5] of Integer = (80, 60, 40, -25, -50);
begin
  ACol := EnsureRange(ACol, 0, 9);
  if ARow <= 0 then Exit(CsThemeBase[ACol]);
  ARow := Min(ARow, 5);
  case ACol of
    0: Result := CsTint(CsThemeBase[ACol], TWhite[ARow]);
    1: Result := CsTint(CsThemeBase[ACol], TBlack[ARow]);
    2: Result := CsTint(CsThemeBase[ACol], TLight[ARow]);
  else
    Result := CsTint(CsThemeBase[ACol], TOther[ARow]);
  end;
end;

type
  { 色の一覧：テーマの色（元の色＋濃淡 5 段）・標準の色・最近使用した色・色なし（自動）・その他の色。見出しは灰色の帯 }
  TCsColorPopup = class(TForm)
  private
    FResult: TColor;
    FPicked: Boolean;
    FCells: array of record R: TRect; C: TColor; Kind: Integer; Cap: string; end;   // Kind 0 色・1 色なし・2 その他・3 見出し・4 区切り線
    FHot: Integer;
    FFill: Boolean;
    procedure DoPaint(Sender: TObject);
    procedure DoMouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure DoMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure DoDeactivate(Sender: TObject);
    procedure Add(const AR: TRect; AC: TColor; AKind: Integer; const ACap: string = '');
    procedure PaintTo(ACanvas: TCanvas);
  public
    constructor CreateAt(const AScreenPt: TPoint; const ANoneCap: string; AFill: Boolean);
  end;

constructor TCsColorPopup.CreateAt(const AScreenPt: TPoint; const ANoneCap: string; AFill: Boolean);
var
  I, J, X, Y, M, CS, P, HH, TH, W: Integer;

  procedure Head(const ACap: string);
  begin
    Add(Rect(1, Y, W - 1, Y + HH), clNone, 3, ACap);
    Y := Y + HH + CsScaleUI(4);
  end;

  procedure TextRow(AKind: Integer; const ACap: string);
  begin
    Add(Rect(M, Y, W - M, Y + TH), clNone, AKind, ACap);
    Y := Y + TH + CsScaleUI(2);
  end;

  procedure ColorRow(const AColors: array of TColor; ACount: Integer);
  var
    K: Integer;
  begin
    for K := 0 to ACount - 1 do
      Add(Rect(M + K * P, Y, M + K * P + CS, Y + CS), AColors[K], 0);
    Y := Y + CS + CsScaleUI(6);
  end;

begin
  inherited CreateNew(nil);
  FFill := AFill;
  FHot := -1;
  BorderStyle := bsNone;
  FormStyle := fsStayOnTop;
  ShowInTaskBar := stNever;
  Color := clWindow;
  M := CsScaleUI(8);
  CS := CsScaleUI(18);
  P := CsScaleUI(22);
  HH := CsScaleUI(22);
  TH := CsScaleUI(26);
  W := M * 2 + 9 * P + CS;
  ClientWidth := W;
  Left := AScreenPt.X;
  Top := AScreenPt.Y;
  Y := CsScaleUI(1);
  { 文字の色は、先頭に「自動」（Excel と同じ） }
  if not AFill then
  begin
    Y := Y + CsScaleUI(3);
    TextRow(1, ANoneCap);
    Y := Y + CsScaleUI(2);
  end;
  Head(rsThemeColors);
  { 元の色の段と、濃淡の 5 段（濃淡は、すき間なしで並べる） }
  for I := 0 to 9 do
    Add(Rect(M + I * P, Y, M + I * P + CS, Y + CS), CsThemeColor(I, 0), 0);
  Y := Y + CS + CsScaleUI(6);
  for J := 1 to 5 do
  begin
    for I := 0 to 9 do
    begin
      X := M + I * P;
      Add(Rect(X, Y, X + CS, Y + CS), CsThemeColor(I, J), 0);
    end;
    Y := Y + CS;
  end;
  Y := Y + CsScaleUI(6);
  Head(rsStandardColors);
  ColorRow(CsStdColors, 10);
  if CsRecentCount > 0 then
  begin
    Head(rsRecentColors);
    ColorRow(CsRecentColors, CsRecentCount);
  end;
  Add(Rect(1, Y, W - 1, Y + 1), clNone, 4);
  Y := Y + CsScaleUI(4);
  { 塗りつぶしの色は、下に「塗りつぶしなし」（Excel と同じ） }
  if AFill then TextRow(1, ANoneCap);
  TextRow(2, rsMoreColors);
  ClientHeight := Y + CsScaleUI(3);
  OnPaint := @DoPaint;
  OnMouseUp := @DoMouse;
  OnMouseMove := @DoMove;
  OnDeactivate := @DoDeactivate;
  KeyPreview := True;
  OnKeyDown := @DoKey;
end;

procedure TCsColorPopup.Add(const AR: TRect; AC: TColor; AKind: Integer; const ACap: string);
begin
  SetLength(FCells, Length(FCells) + 1);
  FCells[High(FCells)].R := AR;
  FCells[High(FCells)].C := AC;
  FCells[High(FCells)].Kind := AKind;
  FCells[High(FCells)].Cap := ACap;
end;

procedure TCsColorPopup.PaintTo(ACanvas: TCanvas);
var
  I, D, IS_: Integer;
  Rc, Sw: TRect;
begin
  ACanvas.Font.Assign(Font);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clWindow;
  ACanvas.FillRect(0, 0, ClientWidth, ClientHeight);
  for I := 0 to High(FCells) do
  begin
    Rc := FCells[I].R;
    case FCells[I].Kind of
      0:
        begin
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := FCells[I].C;
          ACanvas.FillRect(Rc);
          { 白に近い色は、枠で見えるように }
          ACanvas.Brush.Color := $00D4D4D4;
          ACanvas.FrameRect(Rc);
          if I = FHot then
          begin
            ACanvas.Brush.Color := $00267AF2;       // オレンジの枠（Excel のように）
            ACanvas.FrameRect(Rect(Rc.Left - 1, Rc.Top - 1, Rc.Right + 1, Rc.Bottom + 1));
            ACanvas.Brush.Color := clWhite;
            ACanvas.FrameRect(Rect(Rc.Left, Rc.Top, Rc.Right, Rc.Bottom));
          end;
        end;
      3:
        begin
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := $00F0F0F0;
          ACanvas.FillRect(Rc);
          ACanvas.Font.Style := [fsBold];
          ACanvas.Font.Color := $00404040;
          ACanvas.Brush.Style := bsClear;
          ACanvas.TextOut(Rc.Left + CsScaleUI(7), (Rc.Top + Rc.Bottom - ACanvas.TextHeight('Ag')) div 2, FCells[I].Cap);
          ACanvas.Font.Style := [];
        end;
      4:
        begin
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := $00E0E0E0;
          ACanvas.FillRect(Rc);
        end;
    else
      begin
        { 色なし（自動）・その他の色：小さな絵と文字。なぞると、うすい青 }
        if I = FHot then
        begin
          ACanvas.Brush.Style := bsSolid;
          ACanvas.Brush.Color := $00F7E6CD;
          ACanvas.FillRect(Rc);
          ACanvas.Brush.Color := $00E8B67A;
          ACanvas.FrameRect(Rc);
        end;
        IS_ := CsScaleUI(16);
        D := (Rc.Bottom - Rc.Top - IS_) div 2;
        Sw := Rect(Rc.Left + CsScaleUI(4), Rc.Top + D, Rc.Left + CsScaleUI(4) + IS_, Rc.Top + D + IS_);
        if FCells[I].Kind = 1 then
        begin
          ACanvas.Brush.Style := bsSolid;
          if FFill then
          begin
            { 塗りつぶしなし：白い四角に、赤の斜め線 }
            ACanvas.Brush.Color := clWhite;
            ACanvas.FillRect(Sw);
            ACanvas.Pen.Color := $003834D1;
            ACanvas.Pen.Width := Max(1, CsScaleUI(2) div 2 + 1);
            ACanvas.Line(Sw.Left + 1, Sw.Bottom - 2, Sw.Right - 2, Sw.Top + 1);
            ACanvas.Pen.Width := 1;
          end
          else
          begin
            ACanvas.Brush.Color := clBlack;      // 自動：黒
            ACanvas.FillRect(Sw);
          end;
          ACanvas.Brush.Color := $00808080;
          ACanvas.FrameRect(Sw);
        end
        else
          CsPaintIcon(ACanvas, ciMoreColors, Sw.Left, Sw.Top, IS_);
        ACanvas.Font.Style := [];
        ACanvas.Font.Color := clWindowText;
        ACanvas.Brush.Style := bsClear;
        ACanvas.TextOut(Sw.Right + CsScaleUI(8), (Rc.Top + Rc.Bottom - ACanvas.TextHeight('Ag')) div 2, FCells[I].Cap);
      end;
    end;
  end;
  ACanvas.Brush.Color := $00A0A0A0;
  ACanvas.FrameRect(Rect(0, 0, ClientWidth, ClientHeight));
end;

procedure TCsColorPopup.DoPaint(Sender: TObject);
begin
  PaintTo(Canvas);
end;

procedure TCsColorPopup.DoMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
var
  I, H: Integer;
begin
  H := -1;
  for I := 0 to High(FCells) do
    if (FCells[I].Kind in [0, 1, 2]) and PtInRect(FCells[I].R, Point(X, Y)) then begin H := I; Break; end;
  if H <> FHot then
  begin
    FHot := H;
    Invalidate;
  end;
end;

procedure TCsColorPopup.DoKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end;
end;

procedure TCsColorPopup.DoMouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  I, J: Integer;
  D: TColorDialog;
begin
  for I := 0 to High(FCells) do
    if (FCells[I].Kind in [0, 1, 2]) and PtInRect(FCells[I].R, Point(X, Y)) then
    begin
      case FCells[I].Kind of
        0: begin FResult := FCells[I].C; FPicked := True; end;
        1: begin FResult := clNone; FPicked := True; end;
        2:
          begin
            D := TColorDialog.Create(nil);
            try
              if D.Execute then begin FResult := D.Color; FPicked := True; end;
            finally
              D.Free;
            end;
          end;
      end;
      if FPicked and (FResult <> clNone) then
      begin
        { 最近使用した色（先頭へ。重複は除く。10 個まで） }
        for J := 0 to CsRecentCount - 1 do
          if CsRecentColors[J] = FResult then
          begin
            Move(CsRecentColors[J + 1], CsRecentColors[J], (CsRecentCount - J - 1) * SizeOf(TColor));
            Dec(CsRecentCount);
            Break;
          end;
        if CsRecentCount < 10 then Inc(CsRecentCount);
        Move(CsRecentColors[0], CsRecentColors[1], (CsRecentCount - 1) * SizeOf(TColor));
        CsRecentColors[0] := FResult;
      end;
      ModalResult := mrOk;
      Exit;
    end;
end;

procedure TCsColorPopup.DoDeactivate(Sender: TObject);
begin
  if ModalResult = 0 then ModalResult := mrCancel;
end;

{ 色の一覧を出して、選んだ色を返す。AScreenPt は、出す位置（画面）。AFill は、塗りつぶしの色（False は、文字の色） }
function CsChooseColor(const AScreenPt: TPoint; const ANoneCap: string; AFill: Boolean; out AColor: TColor): Boolean;
var
  F: TCsColorPopup;
begin
  F := TCsColorPopup.CreateAt(AScreenPt, ANoneCap, AFill);
  try
    F.ShowModal;
    Result := F.FPicked;
    if Result then AColor := F.FResult;
  finally
    F.Free;
  end;
end;

function CsColorPopupImage(AFill: Boolean): TBitmap;
var
  F: TCsColorPopup;
begin
  if AFill then F := TCsColorPopup.CreateAt(Point(0, 0), rsNoFill, True)
  else F := TCsColorPopup.CreateAt(Point(0, 0), rsAutomatic, False);
  try
    Result := TBitmap.Create;
    Result.PixelFormat := pf24bit;
    Result.SetSize(F.ClientWidth, F.ClientHeight);
    F.PaintTo(Result.Canvas);
  finally
    F.Free;
  end;
end;

{ =====================  TCsBinder  ===================== }

const
  CsBookTag = 1000;           // メニューの項目の Tag：これ以上は、シートの操作（1000 + TCsBookCmd）

{ 罫線のメニューの項目（設計書 7.4.1） }
type
  TCsBorderItemDef = record
    Icon: TCsIcon;
    P1: TCsBorderPreset; S1: TCsLineStyle;      // 1 つ目の操作（bpNone は、枠なし）
    P2: TCsBorderPreset; S2: TCsLineStyle;      // 2 つ目の操作（S2 = lsNone なら、なし）
    Sep: Boolean;                               // この前に区切り線
  end;

const
  { 罫線のメニュー（Excel の並び）。最後の「その他の罫線...」は、セルの書式設定の画面の、罫線のページを出す }
  CsBorderItems: array[0..13] of TCsBorderItemDef = (
    (Icon: ciBorderBottom; P1: bpBottom; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderTop; P1: bpTop; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderLeft; P1: bpLeft; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderRight; P1: bpRight; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderNone; P1: bpNone; S1: lsNone; P2: bpNone; S2: lsNone; Sep: True),
    (Icon: ciBorderAll; P1: bpAll; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderOutline; P1: bpOutline; S1: lsThin; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderThickBox; P1: bpOutline; S1: lsMedium; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderDoubleBottom; P1: bpBottom; S1: lsDouble; P2: bpNone; S2: lsNone; Sep: True),
    (Icon: ciBorderThickBottom; P1: bpBottom; S1: lsMedium; P2: bpNone; S2: lsNone; Sep: False),
    (Icon: ciBorderTopBottom; P1: bpTop; S1: lsThin; P2: bpBottom; S2: lsThin; Sep: False),
    (Icon: ciBorderTopThickBottom; P1: bpTop; S1: lsThin; P2: bpBottom; S2: lsMedium; Sep: False),
    (Icon: ciBorderTopDoubleBottom; P1: bpTop; S1: lsThin; P2: bpBottom; S2: lsDouble; Sep: False),
    (Icon: ciBorderMore; P1: bpNone; S1: lsNone; P2: bpNone; S2: lsNone; Sep: True));
  CsBorderMore = 13;          // その他の罫線...
  CsBorderDefault = 5;        // 罫線のボタンの、はじめの項目（格子）

function CsBorderName(AItem: Integer): string;
begin
  case AItem of
    0: Result := rsBottomBorder;
    1: Result := rsTopBorder;
    2: Result := rsLeftBorder;
    3: Result := rsRightBorder;
    4: Result := rsNoBorder;
    5: Result := rsAllBorders;
    6: Result := rsOutsideBorders;
    7: Result := rsThickOutsideBorders;
    8: Result := rsBottomDoubleBorder;
    9: Result := rsThickBottomBorder;
    10: Result := rsTopAndBottomBorder;
    11: Result := rsTopAndThickBottomBorder;
    12: Result := rsTopAndDoubleBottomBorder;
    13: Result := rsMoreBorders;
  else Result := '';
  end;
end;

function CsBorderItemCount: Integer;
begin
  Result := Length(CsBorderItems);
end;

function CsBorderHint(AItem: Integer): string;
begin
  Result := rsBorders + CsBorderName(AItem) + rsMsg;
end;


constructor TCsBinder.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FFillColor := $00FFFF;
  FFontColor := clRed;
  FBorderItem := CsBorderDefault;
end;

procedure TCsBinder.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);
  if (Operation = opRemove) and (AComponent = FSheet) then
  begin
    FSheet := nil;
    UpdateState;
  end;
end;

procedure TCsBinder.SetSheet(AValue: TCsheet);
begin
  if FSheet = AValue then Exit;
  if FSheet <> nil then FSheet.RemoveFreeNotification(Self);
  FSheet := AValue;
  if FSheet <> nil then FSheet.FreeNotification(Self);
  UpdateState;
end;

{ ボタンの大きさ（96 dpi の px。CsScaleUI で、画面に合わせる。設計書 7.4.1） }
const
  CsBtnW = 34;          // アイコンのボタンの幅
  CsBtnH = 34;          // ボタンの高さ
  CsDropW = 16;         // 分かれた ▼ のボタンの幅
  CsMenuBtnW = 46;      // ▼付きのボタン（アイコン＋▼）の幅
  CsMenuIcon = 20;      // メニューのアイコンの大きさ

function TCsBinder.Btn(AParent: TWinControl; X, Y, W: Integer; AIcon: TCsIcon; const AHint: string): TCsToolButton;
begin
  Result := TCsToolButton.Create(Self);
  Result.Parent := AParent;
  Result.SetBounds(X, Y, W, CsScaleUI(CsBtnH));
  Result.Caption := '';
  Result.Icon := AIcon;
  Result.Hint := AHint;
end;

{ ▼のメニュー（項目のアイコンは、CsIconImages の一覧） }
function TCsBinder.NewMenu(AOwner: TComponent): TPopupMenu;
begin
  Result := TPopupMenu.Create(AOwner);
  Result.Images := CsIconImages(CsScaleUI(CsMenuIcon));
end;

function TCsBinder.AddCmd(AParent: TWinControl; X, Y: Integer; ACmd: TCsCommand; AIcon: TCsIcon; const AHint: string;
  AToggle: Boolean): Integer;
var
  B: TCsToolButton;
  AW: Integer;
begin
  AW := CsScaleUI(CsBtnW);
  B := Btn(AParent, X, Y, AW, AIcon, AHint);
  B.Tag := Ord(ACmd);
  if AToggle then
  begin
    B.GroupIndex := 100 + Ord(ACmd);
    B.AllowAllUp := True;
  end;
  B.OnClick := @CmdClick;
  SetLength(FBtns, Length(FBtns) + 1);
  FBtns[High(FBtns)].Btn := B;
  FBtns[High(FBtns)].Cmd := ACmd;
  FBtns[High(FBtns)].Toggle := AToggle;
  Result := X + AW;
end;

function TCsBinder.ButtonOf(ACmd: TCsCommand): TSpeedButton;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to High(FBtns) do
    if FBtns[I].Cmd = ACmd then begin Result := FBtns[I].Btn; Exit; end;
end;

procedure TCsBinder.BackToSheet;
begin
  if (FSheet <> nil) and (FSheet.InputControl <> nil) and FSheet.InputControl.CanFocus and FSheet.Visible then
    FSheet.InputControl.SetFocus;
end;

procedure TCsBinder.CmdClick(Sender: TObject);
begin
  if FUpdating or (FSheet = nil) then Exit;
  FSheet.Execute(TCsCommand((Sender as TSpeedButton).Tag));
  UpdateState;
  if Owner is TCsMiniBar then FSheet.HideMiniBar(True);
end;

{ ▼付きのボタン：メニュー（命令の並び）を出す。AMainCmd >= 0 なら、絵の部分を押したときは、その命令をそのまま行う }
function TCsBinder.AddMenu(AParent: TWinControl; X, Y: Integer; AIcon: TCsIcon; const AHint: string;
  const ACmds: array of TCsCommand; const ANames: array of string; const AIcons: array of TCsIcon; AMainCmd: Integer;
  AMainToggle: Boolean): Integer;
var
  B: TCsToolButton;
  M: TPopupMenu;
  I: Integer;
  It: TMenuItem;
begin
  if AMainCmd >= 0 then
  begin
    X := AddCmd(AParent, X, Y, ACmds[AMainCmd], AIcon, AHint, AMainToggle);
    B := Btn(AParent, X, Y, CsScaleUI(CsDropW), ciNone, AHint);
  end
  else
    B := Btn(AParent, X, Y, CsScaleUI(CsMenuBtnW), AIcon, AHint);
  B.Drop := True;
  M := NewMenu(B);
  FLastMenu := M;
  for I := 0 to High(ACmds) do
  begin
    It := TMenuItem.Create(M);
    It.Caption := ANames[I];
    It.Tag := Ord(ACmds[I]);
    if I <= High(AIcons) then It.ImageIndex := Ord(AIcons[I]);
    It.OnClick := @MenuCmdClick;
    M.Items.Add(It);
  end;
  B.PopupMenu := M;
  B.Tag := -1;
  B.OnClick := @DropClick;
  Result := X + B.Width;
end;

procedure TCsBinder.DropClick(Sender: TObject);
var
  B: TSpeedButton;
  P: TPoint;
  I: Integer;
begin
  B := Sender as TSpeedButton;
  if (FSheet = nil) or (B.PopupMenu = nil) then Exit;
  for I := 0 to B.PopupMenu.Items.Count - 1 do
    if B.PopupMenu.Items[I].Tag >= CsBookTag then      // シートの操作
      B.PopupMenu.Items[I].Enabled := BookCmdEnabled(TCsBookCmd(B.PopupMenu.Items[I].Tag - CsBookTag))
    else if B.PopupMenu.Items[I].Tag >= 0 then         // 見出し・区切り線は -1
      B.PopupMenu.Items[I].Enabled := FSheet.CommandEnabled(TCsCommand(B.PopupMenu.Items[I].Tag));
  P := B.ClientToScreen(Point(0, B.Height));
  B.PopupMenu.PopUp(P.X, P.Y);
end;

procedure TCsBinder.MenuCmdClick(Sender: TObject);
var
  T: PtrInt;
begin
  if FSheet = nil then Exit;
  T := (Sender as TMenuItem).Tag;
  if T >= CsBookTag then ExecBookCmd(TCsBookCmd(T - CsBookTag))     // シートを消すと、FSheet は nil になる
  else FSheet.Execute(TCsCommand(T));
  UpdateState;
  BackToSheet;
end;

{ ---- シートの操作（設計書 7.4.5） ---- }

procedure TCsBinder.MenuBook(AIndex: Integer; ACmd: TCsBookCmd; const ACaption: string; AIcon: TCsIcon);
var
  It: TMenuItem;
begin
  if FLastMenu = nil then Exit;
  It := TMenuItem.Create(FLastMenu);
  It.Caption := ACaption;
  It.Tag := CsBookTag + Ord(ACmd);
  It.ImageIndex := Ord(AIcon);
  It.OnClick := @MenuCmdClick;
  FLastMenu.Items.Insert(EnsureRange(AIndex, 0, FLastMenu.Items.Count), It);
end;

function TCsBinder.BookCmdEnabled(ACmd: TCsBookCmd): Boolean;
var
  Bk: TCsheetBook;
  I: Integer;
begin
  Result := False;
  if (FSheet = nil) or FSheet.Editing then Exit;
  Bk := FSheet.BookOf;
  if Bk = nil then Exit;
  I := Bk.FSheets.IndexOf(FSheet);
  if I < 0 then Exit;
  if Bk.BookProtected and (ACmd <> bkProtectBook) then Exit;     // 段階 F9：ブックの保護
  case ACmd of
    bkInsertSheet, bkRenameSheet: Result := True;
    bkDeleteSheet: Result := (Bk.VisibleSheetCount > 1) and (FSheet <> Bk.FHost);    // デザイナで置いたシートは、消さない
    bkMoveSheetLeft: Result := I > 0;
    bkMoveSheetRight: Result := I < Bk.SheetCount - 1;
    bkProtectBook: Result := True;
    bkHideSheet: Result := Bk.VisibleSheetCount > 1;
    bkUnhideSheet:
      for I := 0 to Bk.SheetCount - 1 do
        if Bk.SheetVisibility(I) = svHidden then Exit(True);
  end;
end;

procedure TCsBinder.ExecBookCmd(ACmd: TCsBookCmd);
var
  Bk: TCsheetBook;
  Sh: TCsheet;
  I: Integer;
  S: string;
begin
  if not BookCmdEnabled(ACmd) then Exit;
  Sh := FSheet;
  Bk := Sh.BookOf;
  I := Bk.FSheets.IndexOf(Sh);
  case ACmd of
    bkInsertSheet:
      begin
        { いまのシートの前に入れる（Excel と同じ） }
        Bk.AddSheet('');
        Bk.MoveSheet(Bk.SheetCount - 1, I);
        Bk.ActiveIndex := I;
      end;
    bkDeleteSheet: if Bk.ConfirmDelete(I) then Bk.DeleteSheet(I);
    bkRenameSheet:
      begin
        S := Sh.SheetName;
        if Sh.AskText(rsRenameSheet, S) and (Trim(S) <> Sh.SheetName) then
          if not Bk.RenameSheet(I, Trim(S)) then
            Sh.Notice(rsThisNameCannotBeUsedFor);
      end;
    bkMoveSheetLeft: Bk.MoveSheet(I, I - 1);
    bkMoveSheetRight: Bk.MoveSheet(I, I + 1);
    bkHideSheet: Bk.HideSheet(I);
    bkUnhideSheet: Bk.UnhideSheetAsk(Sh);
    bkProtectBook: Bk.ProtectBookAsk(Sh);
  end;
end;

{ ---- 色 ---- }

procedure TCsBinder.ApplyColor(AFill: Boolean; AColor: TColor);
var
  P: TCsStylePatch;
begin
  if FSheet = nil then Exit;
  if AFill then
  begin
    P := CsPatch([spFill]);
    P.Style.FillColor := AColor;
    if AColor <> clNone then FFillColor := AColor;
  end
  else
  begin
    P := CsPatch([spFontColor]);
    P.Style.FontColor := AColor;
    if AColor <> clDefault then FFontColor := AColor;
  end;
  if FSheet.CommandEnabled(cmBold) then FSheet.ApplyStyle(FSheet.Selection, P);
  if FFillBtn <> nil then FFillBtn.Bar := FFillColor;
  if FFontBtn <> nil then FFontBtn.Bar := FFontColor;
  BackToSheet;
end;

function TCsBinder.AddColors(AParent: TWinControl; X, Y: Integer): Integer;
var
  B: TCsToolButton;
  BW, DW: Integer;
begin
  BW := CsScaleUI(CsBtnW);
  DW := CsScaleUI(CsDropW);
  FFillBtn := Btn(AParent, X, Y, BW, ciFillColor, rsFillColor);
  FFillBtn.Bar := FFillColor;
  FFillBtn.OnClick := @FillClick;
  B := Btn(AParent, X + BW, Y, DW, ciNone, rsFillColor);
  B.Drop := True;
  B.OnClick := @FillDrop;
  X := X + BW + DW + CsScaleUI(2);
  FFontBtn := Btn(AParent, X, Y, BW, ciFontColor, rsFontColor);
  FFontBtn.Bar := FFontColor;
  FFontBtn.OnClick := @FontColorClick;
  B := Btn(AParent, X + BW, Y, DW, ciNone, rsFontColor);
  B.Drop := True;
  B.OnClick := @FontColorDrop;
  Result := X + BW + DW;
end;

procedure TCsBinder.FillClick(Sender: TObject);
begin
  if (FSheet <> nil) and FSheet.CommandEnabled(cmBold) then ApplyColor(True, FFillColor);
end;

procedure TCsBinder.FillDrop(Sender: TObject);
var
  C: TColor;
  B: TSpeedButton;
begin
  B := Sender as TSpeedButton;
  if (FSheet <> nil) and FSheet.CommandEnabled(cmBold) and CsChooseColor(B.ClientToScreen(Point(0, B.Height)), rsNoFill, True, C) then
    ApplyColor(True, C);
end;

procedure TCsBinder.FontColorClick(Sender: TObject);
begin
  if (FSheet <> nil) and FSheet.CommandEnabled(cmBold) then ApplyColor(False, FFontColor);
end;

procedure TCsBinder.FontColorDrop(Sender: TObject);
var
  C: TColor;
  B: TSpeedButton;
begin
  B := Sender as TSpeedButton;
  if (FSheet <> nil) and FSheet.CommandEnabled(cmBold) and CsChooseColor(B.ClientToScreen(Point(0, B.Height)), rsAutomatic, False, C) then
  begin
    if C = clNone then C := clDefault;
    ApplyColor(False, C);
  end;
end;

{ ---- 罫線 ---- }

function TCsBinder.AddBorder(AParent: TWinControl; X, Y: Integer): Integer;
var
  B: TCsToolButton;
  I, BW, DW: Integer;
  It: TMenuItem;
begin
  BW := CsScaleUI(CsBtnW);
  DW := CsScaleUI(CsDropW);
  FBorderBtn := Btn(AParent, X, Y, BW, CsBorderItems[FBorderItem].Icon, CsBorderHint(FBorderItem));
  FBorderBtn.OnClick := @BorderClick;
  B := Btn(AParent, X + BW, Y, DW, ciNone, rsBorders2);
  B.Drop := True;
  FBorderMenu := NewMenu(B);
  FLastMenu := FBorderMenu;
  for I := 0 to High(CsBorderItems) do
  begin
    if CsBorderItems[I].Sep then MenuHead(FBorderMenu.Items.Count, '-');
    It := TMenuItem.Create(FBorderMenu);
    It.Caption := CsBorderName(I);
    It.Tag := I;
    It.ImageIndex := Ord(CsBorderItems[I].Icon);
    It.OnClick := @BorderMenuClick;
    FBorderMenu.Items.Add(It);
  end;
  MenuHead(0, rsBorders2);
  B.PopupMenu := FBorderMenu;
  B.OnClick := @BorderDrop;
  Result := X + BW + DW;
end;

procedure TCsBinder.BorderDrop(Sender: TObject);
var
  B: TSpeedButton;
  P: TPoint;
  I: Integer;
  On_: Boolean;
begin
  B := Sender as TSpeedButton;
  if (FSheet = nil) or (B.PopupMenu = nil) then Exit;
  { 項目の Tag は、罫線の項目の番号（命令ではない）。書式を変えられるときだけ使える }
  On_ := FSheet.CommandEnabled(cmBold);
  for I := 0 to B.PopupMenu.Items.Count - 1 do
    if B.PopupMenu.Items[I].Tag >= 0 then B.PopupMenu.Items[I].Enabled := On_;
  P := B.ClientToScreen(Point(0, B.Height));
  B.PopupMenu.PopUp(P.X, P.Y);
end;

procedure TCsBinder.ApplyBorderItem(AItem: Integer);
var
  D: TCsBorderItemDef;
  Sel: TCsRange;
begin
  if (FSheet = nil) or (AItem < 0) or (AItem > High(CsBorderItems)) or not FSheet.CommandEnabled(cmBold) then Exit;
  if AItem = CsBorderMore then
  begin
    CsShowFormatDialog(FSheet, FSheet.Selection, 3);
    UpdateState;
    BackToSheet;
    Exit;
  end;
  D := CsBorderItems[AItem];
  FBorderItem := AItem;
  if FBorderBtn <> nil then
  begin
    FBorderBtn.Icon := D.Icon;
    FBorderBtn.Hint := CsBorderHint(AItem);
  end;
  Sel := FSheet.Selection;
  { 2 つの操作（上罫線＋下罫線など）も、元に戻すは 1 回 }
  FSheet.BeginGroup;
  try
    if D.P1 = bpNone then FSheet.SetBorderPreset(Sel, bpNone, lsNone, clBlack)
    else FSheet.SetBorderPreset(Sel, D.P1, D.S1, clBlack);
    if D.S2 <> lsNone then FSheet.SetBorderPreset(Sel, D.P2, D.S2, clBlack);
  finally
    FSheet.EndGroup;
  end;
  BackToSheet;
end;

procedure TCsBinder.BorderClick(Sender: TObject);
begin
  ApplyBorderItem(FBorderItem);
end;

procedure TCsBinder.BorderMenuClick(Sender: TObject);
begin
  ApplyBorderItem((Sender as TMenuItem).Tag);
end;

{ ---- メニューの見出し（Excel のように、灰色の帯に太字） ---- }

procedure TCsBinder.MenuHead(AIndex: Integer; const ACaption: string);
var
  It: TMenuItem;
begin
  if FLastMenu = nil then Exit;
  It := TMenuItem.Create(FLastMenu);
  It.Caption := ACaption;
  It.Tag := -1;
  if ACaption <> '-' then
  begin
    It.Enabled := False;
    { Default（太字）は使わない：1 つのメニューに 2 つ以上あると、Windows で 2 つ目からの見出しが出なくなった }
    It.OnMeasureItem := @HeadMeasure;
    It.OnDrawItem := @HeadDraw;
  end;
  FLastMenu.Items.Insert(EnsureRange(AIndex, 0, FLastMenu.Items.Count), It);
end;

procedure TCsBinder.HeadMeasure(Sender: TObject; ACanvas: TCanvas; var AWidth, AHeight: Integer);
begin
  AHeight := Max(AHeight, CsScaleUI(24));
end;

procedure TCsBinder.HeadDraw(Sender: TObject; ACanvas: TCanvas; ARect: TRect; AState: TOwnerDrawState);
begin
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := $00F0F0F0;
  ACanvas.FillRect(ARect);
  ACanvas.Font.Style := [fsBold];
  ACanvas.Font.Color := $00404040;
  ACanvas.Brush.Style := bsClear;
  ACanvas.TextOut(ARect.Left + CsScaleUI(8), (ARect.Top + ARect.Bottom - ACanvas.TextHeight('Ag')) div 2,
    (Sender as TMenuItem).Caption);
end;

{ ---- 一覧（フォント名・大きさ・表示形式） ---- }

function TCsBinder.AddFontCombos(AParent: TWinControl; X, Y: Integer): Integer;
var
  I: Integer;
begin
  FCbFont := TComboBox.Create(Self);
  FCbFont.Parent := AParent;
  FCbFont.Font.Size := 10;
  FCbFont.SetBounds(X, Y + CsScaleUI(4), CsScaleUI(150), CsScaleUI(26));
  FCbFont.Items.Assign(Screen.Fonts);
  FCbFont.Hint := rsFont;
  FCbFont.ShowHint := True;
  FCbFont.OnSelect := @FontSelect;
  FCbFont.OnKeyDown := @ComboKeyDown;
  FCbSize := TComboBox.Create(Self);
  FCbSize.Parent := AParent;
  FCbSize.Font.Size := 10;
  FCbSize.SetBounds(X + CsScaleUI(154), Y + CsScaleUI(4), CsScaleUI(60), CsScaleUI(26));
  for I := 0 to High(CsFontSizes) do FCbSize.Items.Add(FloatToStr(CsFontSizes[I]));
  FCbSize.Hint := rsFontSize;
  FCbSize.ShowHint := True;
  FCbSize.OnSelect := @SizeSelect;
  FCbSize.OnKeyDown := @ComboKeyDown;
  Result := X + CsScaleUI(218);
end;

function TCsBinder.AddFmtCombo(AParent: TWinControl; X, Y: Integer): Integer;
begin
  FCbFmt := TComboBox.Create(Self);
  FCbFmt.Parent := AParent;
  FCbFmt.Font.Size := 10;
  FCbFmt.SetBounds(X, Y + CsScaleUI(4), CsScaleUI(126), CsScaleUI(26));
  FCbFmt.Style := csDropDownList;
  FCbFmt.Items.Add(rsGeneral);
  FCbFmt.Items.Add(rsNumber2);
  FCbFmt.Items.Add(rsCurrency);
  FCbFmt.Items.Add(rsDate2);
  FCbFmt.Items.Add(rsTime);
  FCbFmt.Items.Add(rsPercentage);
  FCbFmt.Items.Add(rsText);
  FCbFmt.Hint := rsNumberFormat;
  FCbFmt.ShowHint := True;
  FCbFmt.OnSelect := @FmtSelect;
  Result := X + CsScaleUI(130);
end;

procedure TCsBinder.FontSelect(Sender: TObject);
var
  P: TCsStylePatch;
begin
  if FUpdating or (FSheet = nil) or (FCbFont.Text = '') then Exit;
  P := CsPatch([spFontName]);
  P.Style.FontName := FCbFont.Text;
  FSheet.ApplyStyle(FSheet.Selection, P);
  BackToSheet;
end;

procedure TCsBinder.SizeSelect(Sender: TObject);
var
  P: TCsStylePatch;
  V: Double;
begin
  if FUpdating or (FSheet = nil) then Exit;
  if not TryStrToFloat(Trim(FCbSize.Text), V, CsFS) then begin UpdateState; Exit; end;
  P := CsPatch([spFontSize]);
  P.Style.FontSize := EnsureRange(V, 1, 409);
  FSheet.ApplyStyle(FSheet.Selection, P);
  BackToSheet;
end;

procedure TCsBinder.FmtSelect(Sender: TObject);
const
  Cats: array[0..6] of TCsNumCategory = (ncGeneral, ncNumber, ncCurrency, ncDate, ncTime, ncPercent, ncText);
  Fmts: array[0..6] of string = ('', '0.00', '"¥"#,##0', 'yyyy/m/d', 'h:mm:ss', '0%', '@');
begin
  if FUpdating or (FSheet = nil) or (FCbFmt.ItemIndex < 0) then Exit;
  if FSheet.CommandEnabled(cmBold) then FSheet.SetNumberFormat(FSheet.Selection, Cats[FCbFmt.ItemIndex], Fmts[FCbFmt.ItemIndex]);
  BackToSheet;
end;

{ 一覧：Enter で適用、Esc でやめて、入力受けへ戻る }
procedure TCsBinder.ComboKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    Key := 0;
    if Sender = FCbFont then FontSelect(nil) else SizeSelect(nil);
  end
  else if Key = VK_ESCAPE then
  begin
    Key := 0;
    UpdateState;
    BackToSheet;
  end;
end;

{ ---- 今の状態を映す ---- }

procedure TCsBinder.UpdateState;
var
  I: Integer;
  St: TCsStyle;
  En: Boolean;
  Cat: Integer;
  Nm: string;
begin
  FUpdating := True;
  try
    for I := 0 to High(FBtns) do
    begin
      if FSheet = nil then
      begin
        FBtns[I].Btn.Enabled := False;
        if FBtns[I].Toggle then FBtns[I].Btn.Down := False;
      end
      else
      begin
        FBtns[I].Btn.Enabled := FSheet.CommandEnabled(FBtns[I].Cmd);
        if FBtns[I].Toggle then FBtns[I].Btn.Down := FSheet.CommandChecked(FBtns[I].Cmd);
      end;
    end;
    En := (FSheet <> nil) and FSheet.CommandEnabled(cmBold);
    if FFillBtn <> nil then FFillBtn.Enabled := En;
    if FFontBtn <> nil then FFontBtn.Enabled := En;
    if FBorderBtn <> nil then FBorderBtn.Enabled := En and not FSheet.ObjFormatActive;
    if FSheet <> nil then St := FSheet.CurrentStyle;
    if FCbFont <> nil then
    begin
      FCbFont.Enabled := En;
      if FSheet = nil then FCbFont.Text := ''
      else
      begin
        Nm := St.FontName;
        if Nm = '' then Nm := FSheet.Font.Name;
        if (Nm = '') or SameText(Nm, 'default') then Nm := Screen.MenuFont.Name;       // 既定のフォントは、実際の名前で
        FCbFont.Text := Nm;
      end;
    end;
    if FCbSize <> nil then
    begin
      FCbSize.Enabled := En;
      if FSheet = nil then FCbSize.Text := ''
      else if St.FontSize > 0 then FCbSize.Text := FloatToStr(St.FontSize)
      else FCbSize.Text := IntToStr(FSheet.DefaultFontPoints);
    end;
    if FCbFmt <> nil then
    begin
      FCbFmt.Enabled := En and not ((FSheet <> nil) and FSheet.ObjFormatActive);
      if FSheet = nil then FCbFmt.ItemIndex := -1
      else
      begin
        case St.NumCategory of
          ncGeneral: Cat := 0;
          ncNumber: Cat := 1;
          ncCurrency, ncAccounting: Cat := 2;
          ncDate: Cat := 3;
          ncTime: Cat := 4;
          ncPercent: Cat := 5;
          ncText: Cat := 6;
        else
          Cat := -1;
        end;
        FCbFmt.ItemIndex := Cat;
      end;
    end;
  finally
    FUpdating := False;
  end;
end;

{ =====================  ミニツールバー（設計書 7.2）  ===================== }

constructor TCsMiniBar.CreateFor(ASheet: TCsheet);
var
  X, M, Y2, Y3, W1: Integer;
begin
  inherited Create(ASheet);
  Parent := ASheet;
  Caption := '';
  BevelOuter := bvRaised;
  Color := $00F5F5F5;
  TabStop := False;
  Visible := False;
  FBinder := TCsBinder.Create(Self);
  M := CsScaleUI(4);
  Y2 := M + CsScaleUI(CsBtnH) + CsScaleUI(2);
  { Excel のミニツールバーと同じ並び（設計書 7.2） }
  { 1 段目：フォント・サイズ・拡大・縮小・通貨 ▼・%・桁区切り・結合して中央揃え }
  X := M;
  X := FBinder.AddFontCombos(Self, X, M) + M;
  X := FBinder.AddCmd(Self, X, M, cmFontGrow, ciFontGrow, rsIncreaseFontSize);
  X := FBinder.AddCmd(Self, X, M, cmFontShrink, ciFontShrink, rsDecreaseFontSize);
  X := FBinder.AddMenu(Self, X, M, ciCurrency, rsCurrencyCtrlShift,
    [cmCurrency, cmCurrencyUSD, cmCurrencyEUR, cmCurrencyGBP, cmFormatDialog],
    [rsJapanese, rsEnglishUnitedStates, rsEuro,
     rsEnglishUnitedKingdom, rsMoreCurrencyFormats],
    [ciCurrency, ciCurrencyUSD, ciCurrencyEUR, ciCurrencyGBP, ciFormatDialog], 0);
  FBinder.MenuHead(4, '-');
  X := FBinder.AddCmd(Self, X, M, cmPercent, ciPercent, rsPercentStyle);
  X := FBinder.AddCmd(Self, X, M, cmThousands, ciComma, rsCommaStyle);
  X := FBinder.AddCmd(Self, X, M, cmMergeCenter, ciMergeCenter, rsMergeCenter, True);
  W1 := X;
  { 2 段目：太字・斜体・中央揃え・塗りつぶし ▼・文字の色 ▼・罫線 ▼・小数点以下の桁を増やす・減らす・書式のコピー }
  X := M;
  X := FBinder.AddCmd(Self, X, Y2, cmBold, ciBold, rsBoldCtrlB, True);
  X := FBinder.AddCmd(Self, X, Y2, cmItalic, ciItalic, rsItalicCtrlI, True);
  X := FBinder.AddCmd(Self, X, Y2, cmAlignCenter, ciAlignCenter, rsCenter, True);
  X := FBinder.AddColors(Self, X + CsScaleUI(2), Y2);
  X := FBinder.AddBorder(Self, X + CsScaleUI(2), Y2);
  X := FBinder.AddCmd(Self, X + CsScaleUI(2), Y2, cmDecimalInc, ciDecimalInc, rsIncreaseDecimal);
  X := FBinder.AddCmd(Self, X, Y2, cmDecimalDec, ciDecimalDec, rsDecreaseDecimal);
  X := FBinder.AddCmd(Self, X, Y2, cmFormatPainter, ciFormatPainter, rsFormatPainter, True);
  W1 := Max(W1, X);
  { 3 段目：表示形式・図形 ▼・グラフ ▼ }
  Y3 := Y2 + CsScaleUI(CsBtnH) + CsScaleUI(2);
  X := FBinder.AddFmtCombo(Self, M, Y3) + M;
  X := FBinder.AddObjMenu(Self, X, Y3, '図形', ciShape);
  X := FBinder.AddObjMenu(Self, X, Y3, 'グラフ', ciChart);
  SetBounds(0, 0, Max(W1, X) + M, Y3 + CsScaleUI(CsBtnH) + M);
  FBinder.Sheet := ASheet;
end;

procedure TCsMiniBar.ShowAbove(const ACellRect: TRect);
var
  Sh: TCsheet;
begin
  Sh := Parent as TCsheet;
  Left := EnsureRange(ACellRect.Left, 0, Max(0, Sh.ClientWidth - Width));
  Top := ACellRect.Top - Height - 6;
  if Top < 0 then Top := 0;
  FBinder.UpdateState;
  Visible := True;
  BringToFront;
end;

{ =====================  ボタン列（設計書 7.4）  ===================== }

constructor TCsheetToolbar.Create(AOwner: TComponent);
var
  G: TPanel;
  X, Y: Integer;
begin
  inherited Create(AOwner);
  BevelOuter := bvNone;
  Caption := '';
  Y := CsScaleUI(2);
  Height := CsScaleUI(CsBtnH) + CsScaleUI(8);
  Align := alTop;
  FBinder := TCsBinder.Create(Self);
  { 元に戻す }
  G := NewGroup; X := 2;
  X := FBinder.AddCmd(G, X, Y, cmUndo, ciUndo, rsUndoCtrlZ);
  X := FBinder.AddCmd(G, X, Y, cmRedo, ciRedo, rsRedoCtrlY);
  G.Width := X + 6;
  { クリップボード }
  G := NewGroup; X := 2;
  X := FBinder.AddMenu(G, X, Y, ciPaste, rsPasteCtrlV,
    [cmPaste, cmPasteValues, cmPasteFormats], [rsPaste2, rsValues2, rsFormatting],
    [ciPaste, ciPasteValues, ciPasteFormats], 0);
  FBinder.MenuHead(0, rsPaste2);
  FBinder.MenuHead(2, rsPasteValues);
  FBinder.MenuHead(4, rsOtherPasteOptions);
  X := FBinder.AddCmd(G, X, Y, cmCut, ciCut, rsCutCtrlX);
  X := FBinder.AddCmd(G, X, Y, cmCopy, ciCopy, rsCopyCtrlC);
  X := FBinder.AddCmd(G, X, Y, cmFormatPainter, ciFormatPainter, rsFormatPainter, True);
  G.Width := X + 6;
  { フォント }
  G := NewGroup; X := 2;
  X := FBinder.AddFontCombos(G, X, Y);
  X := FBinder.AddCmd(G, X, Y, cmFontGrow, ciFontGrow, rsIncreaseFontSize);
  X := FBinder.AddCmd(G, X, Y, cmFontShrink, ciFontShrink, rsDecreaseFontSize);
  X := FBinder.AddCmd(G, X, Y, cmBold, ciBold, rsBoldCtrlB, True);
  X := FBinder.AddCmd(G, X, Y, cmItalic, ciItalic, rsItalicCtrlI, True);
  X := FBinder.AddCmd(G, X, Y, cmUnderline, ciUnderline, rsUnderlineCtrlU, True);
  X := FBinder.AddCmd(G, X, Y, cmStrike, ciStrike, rsStrikethroughCtrl, True);
  X := FBinder.AddBorder(G, X, Y);
  X := FBinder.AddColors(G, X, Y);
  G.Width := X + 6;
  { 配置 }
  G := NewGroup; X := 2;
  X := FBinder.AddCmd(G, X, Y, cmAlignTop, ciAlignTop, rsAlignTop, True);
  X := FBinder.AddCmd(G, X, Y, cmAlignMiddle, ciAlignMiddle, rsMiddleAlign, True);
  X := FBinder.AddCmd(G, X, Y, cmAlignBottom, ciAlignBottom, rsAlignBottom, True);
  X := FBinder.AddCmd(G, X, Y, cmAlignLeft, ciAlignLeft, rsAlignLeft, True);
  X := FBinder.AddCmd(G, X, Y, cmAlignCenter, ciAlignCenter, rsCenter, True);
  X := FBinder.AddCmd(G, X, Y, cmAlignRight, ciAlignRight, rsAlignRight, True);
  X := FBinder.AddCmd(G, X, Y, cmIndentDec, ciIndentDec, rsDecreaseIndent);
  X := FBinder.AddCmd(G, X, Y, cmIndentInc, ciIndentInc, rsIncreaseIndent);
  X := FBinder.AddCmd(G, X, Y, cmWrap, ciWrap, rsWrapText2, True);
  X := FBinder.AddMenu(G, X, Y, ciMergeCenter, rsMergeCenter,
    [cmMergeCenter, cmMergeAcross, cmMerge, cmUnmerge],
    [rsMergeCenter, rsMergeAcross, rsMergeCells,
     rsUnmergeCells],
    [ciMergeCenter, ciMergeAcross, ciMerge, ciUnmerge], 0, True);
  G.Width := X + 6;
  { 数値 }
  G := NewGroup; X := 2;
  X := FBinder.AddFmtCombo(G, X, Y);
  X := FBinder.AddMenu(G, X, Y, ciCurrency, rsCurrencyCtrlShift,
    [cmCurrency, cmCurrencyUSD, cmCurrencyEUR, cmCurrencyGBP, cmFormatDialog],
    [rsJapanese, rsEnglishUnitedStates, rsEuro,
     rsEnglishUnitedKingdom, rsMoreCurrencyFormats],
    [ciCurrency, ciCurrencyUSD, ciCurrencyEUR, ciCurrencyGBP, ciFormatDialog], 0);
  FBinder.MenuHead(4, '-');
  X := FBinder.AddCmd(G, X, Y, cmPercent, ciPercent, rsPercentStyle);
  X := FBinder.AddCmd(G, X, Y, cmThousands, ciComma, rsCommaStyle);
  X := FBinder.AddCmd(G, X, Y, cmDecimalInc, ciDecimalInc, rsIncreaseDecimal);
  X := FBinder.AddCmd(G, X, Y, cmDecimalDec, ciDecimalDec, rsDecreaseDecimal);
  G.Width := X + 6;
  { セル }
  G := NewGroup; X := 2;
  X := FBinder.AddCmd(G, X, Y, cmTableStyle, ciTableStyle, rsFormatAsTable);
  X := FBinder.AddMenu(G, X, Y, ciInsert, rsInsert, [cmInsertCells, cmInsertRows, cmInsertCols],
    [rsInsertCells, rsInsertSheetRows, rsInsertSheetColumns],
    [ciInsertCells, ciInsertRows, ciInsertCols]);
  FBinder.MenuHead(3, '-');
  FBinder.MenuBook(4, bkInsertSheet, rsInsertSheet, ciInsertSheet);
  X := FBinder.AddMenu(G, X, Y, ciDelete, rsDelete, [cmDeleteCells, cmDeleteRows, cmDeleteCols],
    [rsDeleteCells, rsDeleteSheetRows, rsDeleteSheetColumns],
    [ciDeleteCells, ciDeleteRows, ciDeleteCols]);
  FBinder.MenuHead(3, '-');
  FBinder.MenuBook(4, bkDeleteSheet, rsDeleteSheet, ciDeleteSheet);
  X := FBinder.AddMenu(G, X, Y, ciFormat, rsFormat2,
    [cmRowHeight, cmAutoFitRow, cmColWidth, cmAutoFitCol, cmHideRows, cmShowRows, cmHideCols, cmShowCols, cmProtectSheet,
     cmLockCells, cmFormatDialog],
    [rsRowHeight3, rsAutoFitRowHeight, rsColumnWidth3,
     rsAutoFitColumnWidth, rsHideRows, rsUnhideRows,
     rsHideColumns, rsUnhideColumns, rsProtectSheet2,
     rsLockCell, rsFormatCells3],
    [ciRowHeight, ciAutoFitRow, ciColWidth, ciAutoFitCol, ciHideRows, ciShowRows, ciHideCols, ciShowCols, ciProtectSheet,
     ciLock, ciFormatDialog]);
  FBinder.MenuHead(0, rsCellSize);
  FBinder.MenuHead(5, rsVisibility);
  FBinder.MenuBook(10, bkHideSheet, rsHideSheet, ciHideCols);
  FBinder.MenuBook(11, bkUnhideSheet, rsUnhideSheet, ciShowCols);
  FBinder.MenuHead(12, '-');
  FBinder.MenuHead(12, rsOrganizeSheets);
  FBinder.MenuBook(13, bkRenameSheet, rsRenameSheet2, ciRenameSheet);
  FBinder.MenuBook(14, bkMoveSheetLeft, rsMoveSheetLeft, ciMoveSheetLeft);
  FBinder.MenuBook(15, bkMoveSheetRight, rsMoveSheetRight, ciMoveSheetRight);
  { 段階 F9：保護（シートの保護・ブックの保護・セルのロック） }
  FBinder.MenuHead(17, rsProtection);
  FBinder.MenuBook(19, bkProtectBook, rsProtectWorkbook, ciProtectBook);
  FBinder.MenuHead(21, '-');
  G.Width := X + 6;
  { 表示 }
  G := NewGroup; X := 2;
  X := FBinder.AddMenu(G, X, Y, ciFreeze, rsFreezePanes,
    [cmFreezeHere, cmFreezeTopRow, cmFreezeFirstCol, cmUnfreeze],
    [rsFreezePanes2, rsFreezeTopRow, rsFreezeFirstColumn,
     rsUnfreezePanes],
    [ciFreezeHere, ciFreezeTopRow, ciFreezeFirstCol, ciUnfreeze]);
  G.Width := X + 6;
  { 編集 }
  G := NewGroup; X := 2;
  X := FBinder.AddMenu(G, X, Y, ciAutoSum, rsAutoSumSum,
    [cmAutoSum, cmAutoAverage, cmAutoCount, cmAutoMax, cmAutoMin, cmInsertFunction],
    [rsSum, rsAverage, rsCountNumbers, rsMax, rsMin,
     rsMoreFunctionsShiftF3],
    [ciAutoSum, ciAverage, ciCount, ciMax, ciMin, ciInsertFunction], 0);
  FBinder.MenuHead(5, '-');
  X := FBinder.AddMenu(G, X, Y, ciClear, rsClear, [cmClearAll, cmClearFormats, cmClearContents],
    [rsClearAll, rsClearFormats, rsClearContents2],
    [ciClear, ciClearFormats, ciClearContents]);
  X := FBinder.AddMenu(G, X, Y, ciFill, rsFill2, [cmFillDown, cmFillRight, cmFillUp, cmFillLeft, cmFillSeries],
    [rsDownCtrlD, rsRightCtrlR,
     rsUp, rsLeft3, rsSeries2],
    [ciFillDown, ciFillRight, ciFillUp, ciFillLeft, ciFill]);
  X := FBinder.AddMenu(G, X, Y, ciSort, rsSort, [cmSortAsc, cmSortDesc, cmSortCustom],
    [rsSortAToZ, rsSortZToA, rsCustomSort2],
    [ciSortAsc, ciSortDesc, ciSort]);
  X := FBinder.AddCmd(G, X, Y, cmFind, ciFind, rsFindSelectCtrlF);
  G.Width := X + 6;
  AddSheetCmdGroups;                           // S1：登録した命令の組
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;
  FTimer.OnTimer := @Tick;
  Relayout;
  FBinder.UpdateState;
end;

function TCsheetToolbar.NewGroup: TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := Self;
  Result.BevelOuter := bvNone;
  Result.Caption := '';
  Result.Height := CsScaleUI(CsBtnH) + CsScaleUI(4);
  SetLength(FGroups, Length(FGroups) + 1);
  FGroups[High(FGroups)] := Result;
end;

function TCsheetToolbar.GetGroupCount: Integer;
begin
  Result := Length(FGroups);
end;

procedure TCsheetToolbar.BoundChanged;
begin
  FBinder.Sheet := CurrentSheet;
  FBinder.UpdateState;
end;

procedure TCsheetToolbar.SheetNotify(ASheet: TCsheet; AKind: TCsNotifyKind; const AText: string; AFlag: Boolean);
begin
  if AKind in [nkSelection, nkChanged, nkBeginEdit, nkEndEdit] then FBinder.UpdateState;
end;

function TCsheetToolbar.AddGroup: Integer;
begin
  NewGroup.Width := 8;
  Result := High(FGroups);
  Relayout;
end;

function TCsheetToolbar.AddButton(AGroup: Integer; const ACaption, AHint: string; AOnClick: TNotifyEvent;
  AWidth: Integer): TSpeedButton;
var
  G: TPanel;
  X: Integer;
begin
  if (AGroup < 0) or (AGroup > High(FGroups)) then raise ECsRef.Create(rsGroupIndexIsOutOfRange);
  G := FGroups[AGroup];
  X := G.Width - 6;
  if AWidth <= 0 then AWidth := CsScaleUI(CsBtnW);
  Result := TSpeedButton.Create(Self);
  Result.Parent := G;
  Result.SetBounds(X, CsScaleUI(2), AWidth, CsScaleUI(CsBtnH));
  Result.Caption := ACaption;
  Result.Hint := AHint;
  Result.ShowHint := True;
  Result.Flat := True;
  Result.Font.Size := 10;
  Result.OnClick := AOnClick;
  G.Width := X + AWidth + 6;
  Relayout;
end;

function TCsheetToolbar.AddButton(AGroup: Integer; AIcon: TCsIcon; const AHint: string; AOnClick: TNotifyEvent): TSpeedButton;
var
  B: TCsToolButton;
begin
  Result := AddButton(AGroup, '', AHint, AOnClick);
  { 文字のボタンを、アイコンのボタンに差し替える（位置・大きさは、そのまま） }
  B := TCsToolButton.Create(Self);
  B.Parent := Result.Parent;
  B.BoundsRect := Result.BoundsRect;
  B.Icon := AIcon;
  B.Hint := AHint;
  B.OnClick := AOnClick;
  Result.Free;
  Result := B;
end;

procedure TCsheetToolbar.UpdateState;
begin
  FBinder.UpdateState;
end;

function TCsheetToolbar.ButtonOf(ACmd: TCsCommand): TSpeedButton;
begin
  Result := FBinder.ButtonOf(ACmd);
end;

procedure TCsheetToolbar.Tick(Sender: TObject);
begin
  if Visible and (FBinder.Sheet <> nil) and not (csDesigning in ComponentState) then FBinder.UpdateState;
end;

{ 組の単位で、折り返す。高さは、段の数で決める }
procedure TCsheetToolbar.Relayout;
var
  I, X, Y, RowH: Integer;
begin
  if FLaying then Exit;
  FLaying := True;
  try
    X := 2;
    Y := 2;
    RowH := CsScaleUI(CsBtnH) + CsScaleUI(4);
    for I := 0 to High(FGroups) do
    begin
      if (X > 2) and (X + FGroups[I].Width > ClientWidth) then
      begin
        X := 2;
        Inc(Y, RowH + 2);
      end;
      FGroups[I].SetBounds(X, Y, FGroups[I].Width, RowH);
      Inc(X, FGroups[I].Width + 2);
    end;
    Height := Y + RowH + 2;
  finally
    FLaying := False;
  end;
end;

procedure TCsheetToolbar.Resize;
begin
  inherited Resize;
  Relayout;
end;
