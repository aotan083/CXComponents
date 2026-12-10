{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  S1（設計書 TCsheet_Extension_Design.md 3.5）：浮かぶ物（図形・グラフなど。TCsObj）の画面。
  中身・元に戻すは、データ層（uCsData_obj.inc）。ここは、描く・選ぶ・動かす・キー・ダブルクリック・右クリックのメニューと、
  外のパッケージが種類ごとの画面（CsRegisterObjUI）と命令（CsRegisterSheetCommand）を登録する口。
  動かし方は画像（uCsheet_image.inc）と同じ（8 つの取っ手・Shift で縦横の比）。画像のコードは変えないで、並べて作る。 }

type
  TCsObjUIEnt = record
    Kind: string;
    Edit, DblClick: TCsObjUIProc;
  end;

var
  GObjUIs: array of TCsObjUIEnt;
  GObjEds: array of record Kind: string; Factory: TCsObjEditorFactory; end;

procedure CsRegisterObjEditor(const AKind: string; AFactory: TCsObjEditorFactory);
var
  I: Integer;
begin
  for I := 0 to High(GObjEds) do
    if SameText(GObjEds[I].Kind, AKind) then begin GObjEds[I].Factory := AFactory; Exit; end;
  SetLength(GObjEds, Length(GObjEds) + 1);
  GObjEds[High(GObjEds)].Kind := AKind;
  GObjEds[High(GObjEds)].Factory := AFactory;
end;

procedure TCsObjEditor.ImeStart; begin end;
procedure TCsObjEditor.ImeComposition(const S: string; ACursor: Integer); begin end;
procedure TCsObjEditor.ImeResult(const S: string); begin end;
procedure TCsObjEditor.ImeEnd; begin end;
procedure TCsObjEditor.MouseDown(X, Y: Integer; AShift: TShiftState; ADouble, ATriple: Boolean); begin end;
procedure TCsObjEditor.MouseMove(X, Y: Integer); begin end;
procedure TCsObjEditor.ApplyPatch(const APatch: TCsStylePatch); begin end;
function TCsObjEditor.CaretPoint(out APt: TPoint; out AHeight: Integer): Boolean;
begin
  APt := Point(0, 0);
  AHeight := 0;
  Result := False;
end;

function TCsheet.ObjEditing: Boolean;
begin
  Result := FObjEd <> nil;
end;

function TCsheet.BeginObjEdit(AIndex: Integer): Boolean;
var
  I: Integer;
  Ed: TCsObjEditor;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FData.ObjCount) or not ObjEditable then Exit;
  if FObjEd <> nil then EndObjEdit(True);
  Ed := nil;
  for I := 0 to High(GObjEds) do
    if SameText(GObjEds[I].Kind, FData.Objs[AIndex].Kind) then
    begin
      Ed := GObjEds[I].Factory(Self, AIndex);
      Break;
    end;
  if Ed = nil then Exit;
  Ed.Sheet := Self;
  Ed.Index := AIndex;
  FObjEd := Ed;
  FObjEdIdx := AIndex;
  FObjEdMouse := False;
  SetSelObj(AIndex);
  if FMode <> smReady then CommitEdit;
  if (FInp <> nil) and FInp.CanFocus and not FInp.Focused then FInp.SetFocus;
  Invalidate;
  Notify(nkSelection);
  Result := True;
end;

procedure TCsheet.EndObjEdit(ACommit: Boolean);
var
  Ed: TCsObjEditor;
  O: TCsObj;
  Idx: Integer;
begin
  if FObjEd = nil then Exit;
  Ed := FObjEd;
  Idx := FObjEdIdx;
  FObjEd := nil;                         // 先に外す（確定の中で、また呼ばれても二重にならない）
  FObjEdMouse := False;
  try
    if ACommit and (Idx >= 0) and (Idx < FData.ObjCount) then
    begin
      O := Ed.Commit;
      if O <> nil then SetObj(Idx, O);
    end;
  finally
    Ed.Free;
  end;
  {$IFDEF MSWINDOWS}
  Windows.DestroyCaret;
  {$ENDIF}
  if (FInp <> nil) and (FMode = smReady) then InputPlace;      // 入力受けを、図の上から戻す
  Invalidate;
  Notify(nkSelection);
end;

procedure TCsheet.ObjEditCaretMoved;
{$IFDEF MSWINDOWS}
var
  H: HIMC;
  CF: COMPOSITIONFORM;
  CA: CANDIDATEFORM;
  P: TPoint;
  Hh: Integer;
begin
  if (FObjEd = nil) or (FInp = nil) or not FInp.HandleAllocated then Exit;
  Invalidate;                                  // カーソルが動いたら、必ず描き直す（IME の準備ができなくても）
  if not FInp.Composing then
  begin
    { 組み中でないときは、入力受けを図の上へ出さない（白い縦棒が、カーソルの代わりに見えてしまう） }
    Windows.DestroyCaret;
    FInp.SetBounds(-10, -10, 1, 1);
    Exit;
  end;
  if not FObjEd.CaretPoint(P, Hh) then Exit;
  { 組み中は、入力受けを、カーソルの場所へ動かす（新しい IME は、入力を受ける窓の位置を見るため。
    原点に出てしまうのを防ぐ）。Windows のカーソルも同じ場所に置く }
  FInp.SetBounds(P.X, P.Y, 2, Max(2, Hh));
  CreateCaret(FInp.Handle, 0, 1, Max(2, Hh));
  SetCaretPos(0, 0);
  H := ImmGetContext(FInp.Handle);
  if H = 0 then Exit;
  try
    FillChar(CF, SizeOf(CF), 0);
    CF.dwStyle := CFS_POINT;
    CF.ptCurrentPos := Point(0, 0);
    ImmSetCompositionWindow(H, @CF);
    FillChar(CA, SizeOf(CA), 0);
    CA.dwStyle := CFS_EXCLUDE;
    CA.ptCurrentPos := Point(0, Max(2, Hh));
    CA.rcArea := Rect(0, 0, 2, Max(2, Hh));
    ImmSetCandidateWindow(H, @CA);
  finally
    ImmReleaseContext(FInp.Handle, H);
  end;
end;
{$ELSE}
begin
  Invalidate;
end;
{$ENDIF}

var
  GSheetCmds: array of TCsSheetCommand;

procedure CsRegisterObjUI(const AKind: string; AEdit: TCsObjUIProc; ADblClick: TCsObjUIProc);
var
  I: Integer;
begin
  for I := 0 to High(GObjUIs) do
    if SameText(GObjUIs[I].Kind, AKind) then
    begin
      GObjUIs[I].Edit := AEdit;
      GObjUIs[I].DblClick := ADblClick;
      Exit;
    end;
  SetLength(GObjUIs, Length(GObjUIs) + 1);
  GObjUIs[High(GObjUIs)].Kind := AKind;
  GObjUIs[High(GObjUIs)].Edit := AEdit;
  GObjUIs[High(GObjUIs)].DblClick := ADblClick;
end;

function CsObjUIIndex(const AKind: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(GObjUIs) do
    if SameText(GObjUIs[I].Kind, AKind) then Exit(I);
  Result := -1;
end;

function CsRegisterSheetCommand(const AGroup, ACaption, AHint: string; AProc: TCsSheetCommandProc;
  AEnabled: TCsSheetCommandEnabled): Integer;
begin
  SetLength(GSheetCmds, Length(GSheetCmds) + 1);
  Result := High(GSheetCmds);
  GSheetCmds[Result].Group := AGroup;
  GSheetCmds[Result].Caption := ACaption;
  GSheetCmds[Result].Hint := AHint;
  GSheetCmds[Result].Proc := AProc;
  GSheetCmds[Result].Enabled := AEnabled;
end;

function CsSheetCommandCount: Integer;
begin
  Result := Length(GSheetCmds);
end;

function CsSheetCommand(AIndex: Integer): TCsSheetCommand;
begin
  if (AIndex < 0) or (AIndex > High(GSheetCmds)) then
    raise ECsRef.CreateFmt(rsCommandIndexDIsOutOf, [AIndex]);
  Result := GSheetCmds[AIndex];
end;

procedure CsRunSheetCommand(AIndex: Integer; ASheet: TCsheet);
begin
  if (ASheet = nil) or (AIndex < 0) or (AIndex > High(GSheetCmds)) or not Assigned(GSheetCmds[AIndex].Proc) then Exit;
  if Assigned(GSheetCmds[AIndex].Enabled) and not GSheetCmds[AIndex].Enabled(ASheet) then Exit;
  GSheetCmds[AIndex].Proc(ASheet);
end;

{ ---------- API ---------- }

function TCsheet.ObjCount: Integer;
begin
  Result := FData.ObjCount;
end;

function TCsheet.Obj(AIndex: Integer): TCsObj;
begin
  if (AIndex < 0) or (AIndex >= FData.ObjCount) then
    raise ECsRef.CreateFmt(rsObjectIndexDIsOutOf, [AIndex]);
  Result := FData.Objs[AIndex];
end;

function TCsheet.AddObj(AObj: TCsObj): Integer;
begin
  if AObj = nil then raise ECsRef.Create(rsNoObject);
  try
    CheckCell(AObj.Col, AObj.Row);
  except
    AObj.Free;
    raise;
  end;
  Result := FData.AddObj(AObj);
  SyncConnectors;
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.SetObj(AIndex: Integer; AObj: TCsObj);
begin
  if AObj = nil then raise ECsRef.Create(rsNoObject);
  try
    Obj(AIndex);
    CheckCell(AObj.Col, AObj.Row);
  except
    AObj.Free;
    raise;
  end;
  FData.SetObj(AIndex, AObj);
  SyncConnectors;
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.DeleteObj(AIndex: Integer);
begin
  Obj(AIndex);
  FSelExtra := nil;
  if FSelObj = AIndex then FSelObj := -1
  else if FSelObj > AIndex then Dec(FSelObj);
  FData.DeleteObj(AIndex);
  SyncConnectors;
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.MoveObj(AFrom, ATo: Integer);
begin
  Obj(AFrom);
  if ATo < 0 then ATo := 0;
  if ATo >= FData.ObjCount then ATo := FData.ObjCount - 1;
  if AFrom = ATo then Exit;
  FSelExtra := nil;
  if FSelObj = AFrom then FSelObj := ATo;
  FData.MoveObj(AFrom, ATo);
  SetModified(True);
  Invalidate;
end;

{ 置いた場所（セル・ずれ・大きさ。点）の、画面の上の位置。ARefC・ARefR（LCL の番号）の左上 ARef から数える。
  見えないと分かれば False（画像の ImgRectFrom と同じ数え方） }
function TCsheet.AnchorRectFrom(ACol, ARow, ADX, ADY, AW, AH, ARefC, ARefR: Integer; const ARef: TPoint;
  out ARect: TRect): Boolean;
var
  X, Y, K, C, R, W, H: Integer;
begin
  Result := False;
  ARect := Rect(0, 0, 0, 0);
  C := ACol + 1;
  R := ARow + 1;
  W := Px(AW);
  H := Px(AH);
  X := ARef.X;
  if C >= ARefC then
    for K := ARefC to C - 1 do
    begin
      Inc(X, inherited ColWidths[K]);
      if X > ClientWidth then Exit;
    end
  else
    for K := ARefC - 1 downto C do
    begin
      Dec(X, inherited ColWidths[K]);
      if X + Px(ADX) + W < 0 then Exit;
    end;
  Y := ARef.Y;
  if R >= ARefR then
    for K := ARefR to R - 1 do
    begin
      Inc(Y, inherited RowHeights[K]);
      if Y > ClientHeight then Exit;
    end
  else
    for K := ARefR - 1 downto R do
    begin
      Dec(Y, inherited RowHeights[K]);
      if Y + Px(ADY) + H < 0 then Exit;
    end;
  ARect := Rect(X + Px(ADX), Y + Px(ADY), X + Px(ADX) + W, Y + Px(ADY) + H);
  Result := True;
end;

function TCsheet.ObjRectFrom(AIndex, ARefC, ARefR: Integer; const ARef: TPoint; out ARect: TRect): Boolean;
begin
  ARect := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= FData.ObjCount) then Exit(False);
  with FData.Objs[AIndex] do
    Result := AnchorRectFrom(Col, Row, DX, DY, Width, Height, ARefC, ARefR, ARef, ARect);
end;

function TCsheet.ObjRect(AIndex: Integer): TRect;
var
  V, Rc: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not HandleAllocated then Exit;
  V := GCache.VisibleGrid;
  Rc := CellRect(V.Left, V.Top);
  if not ObjRectFrom(AIndex, V.Left, V.Top, Rc.TopLeft, Result) then Result := Rect(0, 0, 0, 0);
end;

function TCsheet.ObjAt(X, Y: Integer): Integer;
var
  I: Integer;
  S0, E0: TPoint;
begin
  Result := -1;
  if FData.ObjCount = 0 then Exit;
  if not HandleAllocated or (X < CellRect(0, 0).Right) or (Y < CellRect(0, 0).Bottom) then Exit;    // 見出しの上は、物を選ばない
  for I := FData.ObjCount - 1 downto 0 do
    if FData.Objs[I].IsLineObj then
    begin
      { 線は、線の近く（5 画素）だけ。枠の中全体では、後ろの物が選べなくなる }
      if LineHitPx(I, X, Y) then Exit(I);
    end
    else if ObjHitPx(I, X, Y) then Exit(I);
end;

{ 線 I の近く（5 画素）か。折れ線・曲線は、その形の線に沿って見る }
function TCsheet.LineHitPx(I, X, Y: Integer): Boolean;
var
  O: TCsObj;
  Pts: TCsPointFs;
  R: TRect;
  Sc: Double;
  K: Integer;
  A, B, S0, E0: TPoint;
begin
  Result := False;
  O := FData.Objs[I];
  R := ObjRect(I);
  if IsRectEmpty(R) then Exit;
  if O.ConnPolyline(O.Width * 0.75, O.Height * 0.75, Pts) then
  begin
    Sc := ObjPaintScale;
    for K := 0 to High(Pts) - 1 do
    begin
      A := Point(R.Left + Round(Pts[K].X * Sc), R.Top + Round(Pts[K].Y * Sc));
      B := Point(R.Left + Round(Pts[K + 1].X * Sc), R.Top + Round(Pts[K + 1].Y * Sc));
      if SegDist2(Point(X, Y), A, B) <= Sqr(Px(5) + 1.0) then Exit(True);
    end;
    Exit;
  end;
  Result := LinePxEnds(I, S0, E0) and (SegDist2(Point(X, Y), S0, E0) <= Sqr(Px(5) + 1.0));
end;

{ 物 I の上か（回した物は、回した枠の中。画面の位置） }
function TCsheet.ObjHitPx(I, X, Y: Integer): Boolean;
var
  R: TRect;
  Sc: Double;
  O: TCsObj;
begin
  R := ObjRect(I);
  Result := False;
  if IsRectEmpty(R) then Exit;
  O := FData.Objs[I];
  if O.RotDeg = 0 then Exit(PtInRect(R, Point(X, Y)));
  Sc := ObjPaintScale;
  Result := O.HitFrame((X - R.Left) / Sc, (Y - R.Top) / Sc, O.Width * 0.75, O.Height * 0.75);
end;

procedure TCsheet.ZOrderObj(AIndex, AOp: Integer);
var
  O: TCsObj;
  K: Integer;
begin
  Obj(AIndex);
  O := FData.Objs[AIndex];
  FData.MoveZ(False, AIndex, AOp);
  FSelExtra := nil;
  for K := 0 to FData.ObjCount - 1 do
    if FData.Objs[K] = O then
    begin
      if FSelObj = AIndex then FSelObj := K;
      Break;
    end;
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.ZOrderImage(AIndex, AOp: Integer);
begin
  if (AIndex < 0) or (AIndex >= FData.ImageCount) then raise ECsRef.Create(rsNoObject);
  FData.MoveZ(True, AIndex, AOp);
  { 画像の並びが変わることがあるので、選びは外す }
  FSelImage := -1;
  SetModified(True);
  Invalidate;
end;

procedure TCsheet.AnchorFromOffset(var ACol, ARow, ADX, ADY: Integer);
begin
  NormalizeAnchor(ACol, ARow, ADX, ADY);
end;

function TCsheet.PointDrawing: Boolean;
begin
  Result := FPDraw;
end;

procedure TCsheet.StartPointDraw(AClosed, ASmooth: Boolean; AProc: TCsPointDrawProc);
begin
  FPDraw := True;
  FPDPts := nil;
  FPDClosed := AClosed;
  FPDSmooth := ASmooth;
  FPDProc := AProc;
  FPDCur := Point(-1, -1);
  SetSelObj(-1);
  Cursor := crCross;
  Invalidate;
end;

procedure TCsheet.PointDrawAdd(X, Y: Integer);
begin
  SetLength(FPDPts, Length(FPDPts) + 1);
  FPDPts[High(FPDPts)] := Point(X, Y);
  FPDCur := Point(X, Y);
  Invalidate;
end;

procedure TCsheet.FinishPointDraw(ACancel: Boolean);
var
  Pts: array of TPoint;
  Rel: array of TCsPointF;
  Cl0: TPoint;
  Rc: TRect;
  K: Integer;
  Proc: TCsPointDrawProc;
  Cl, Sm: Boolean;

  function Unpx(AValue: Integer): Double;
  begin
    Result := AValue * 100 / FZoom * 96 / Font.PixelsPerInch;
  end;

begin
  if not FPDraw then Exit;
  FPDraw := False;
  Pts := FPDPts;
  Proc := FPDProc;
  Cl := FPDClosed;
  Sm := FPDSmooth;
  FPDPts := nil;
  Cursor := crDefault;
  Invalidate;
  if ACancel or (Length(Pts) < 2) or not Assigned(Proc) then Exit;
  Cl0 := MouseToCell(Pts[0]);
  if (Cl0.X < 1) or (Cl0.Y < 1) then Exit;
  Rc := CellRect(Cl0.X, Cl0.Y);
  SetLength(Rel, Length(Pts));
  for K := 0 to High(Pts) do Rel[K] := CsPointF(Unpx(Pts[K].X - Pts[0].X), Unpx(Pts[K].Y - Pts[0].Y));
  Proc(Self, Cl0.X - 1, Cl0.Y - 1, Round(Unpx(Pts[0].X - Rc.Left)), Round(Unpx(Pts[0].Y - Rc.Top)), Rel, Cl, Sm);
end;

{ 打った点と、ゴム紐（最後の点から今のマウスまで）を重ねて描く }
procedure TCsheet.PointDrawPaint(ACanvas: TCanvas);
var
  K: Integer;
begin
  if not FPDraw or (Length(FPDPts) = 0) then Exit;
  ACanvas.Brush.Style := bsClear;
  ACanvas.Pen.Color := $00B46E3C;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.MoveTo(FPDPts[0].X, FPDPts[0].Y);
  for K := 1 to High(FPDPts) do ACanvas.LineTo(FPDPts[K].X, FPDPts[K].Y);
  if (FPDCur.X >= 0) then
  begin
    ACanvas.Pen.Style := psDot;
    ACanvas.LineTo(FPDCur.X, FPDCur.Y);
    if FPDClosed then ACanvas.LineTo(FPDPts[0].X, FPDPts[0].Y);
    ACanvas.Pen.Style := psSolid;
  end;
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clWhite;
  for K := 0 to High(FPDPts) do ACanvas.Rectangle(FPDPts[K].X - 3, FPDPts[K].Y - 3, FPDPts[K].X + 4, FPDPts[K].Y + 4);
end;

function TCsheet.IsObjSelected(AIndex: Integer): Boolean;
var
  K: Integer;
begin
  Result := (AIndex >= 0) and (AIndex = GetSelObj);
  if not Result then
    for K := 0 to High(FSelExtra) do
      if FSelExtra[K] = AIndex then Exit(True);
end;

function TCsheet.SelectedObjs: TIntegerDynArray;
var
  K, J, T: Integer;
begin
  Result := nil;
  if GetSelObj < 0 then Exit;
  SetLength(Result, 1);
  Result[0] := FSelObj;
  for K := 0 to High(FSelExtra) do
    if (FSelExtra[K] >= 0) and (FSelExtra[K] < FData.ObjCount) and (FSelExtra[K] <> FSelObj) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FSelExtra[K];
    end;
  for K := 0 to High(Result) - 1 do
    for J := K + 1 to High(Result) do
      if Result[J] < Result[K] then begin T := Result[K]; Result[K] := Result[J]; Result[J] := T; end;
end;

procedure TCsheet.ToggleSelObj(AIndex: Integer);
var
  K, J: Integer;
begin
  if (AIndex < 0) or (AIndex >= FData.ObjCount) then Exit;
  if GetSelObj < 0 then begin SetSelObj(AIndex); Exit; end;
  FSelImage := -1;
  if AIndex = FSelObj then
  begin
    if Length(FSelExtra) = 0 then begin SetSelObj(-1); Exit; end;
    FSelObj := FSelExtra[0];
    for K := 1 to High(FSelExtra) do FSelExtra[K - 1] := FSelExtra[K];
    SetLength(FSelExtra, Length(FSelExtra) - 1);
  end
  else
  begin
    for K := 0 to High(FSelExtra) do
      if FSelExtra[K] = AIndex then
      begin
        for J := K + 1 to High(FSelExtra) do FSelExtra[J - 1] := FSelExtra[J];
        SetLength(FSelExtra, Length(FSelExtra) - 1);
        Invalidate;
        Notify(nkSelection);
        Exit;
      end;
    SetLength(FSelExtra, Length(FSelExtra) + 1);
    FSelExtra[High(FSelExtra)] := AIndex;
  end;
  Invalidate;
  Notify(nkSelection);
end;

procedure TCsheet.DeleteSelectedObjs;
var
  L: TIntegerDynArray;
  K: Integer;
begin
  L := SelectedObjs;
  BeginGroup;
  try
    for K := High(L) downto 0 do DeleteObj(L[K]);
  finally
    EndGroup;
  end;
  FSelObj := -1;
  FSelExtra := nil;
  Invalidate;
end;

{ グループにする：選んだ物（図形・線・グループ）を、いちばん左上のセルを原点とした位置・大きさにして、作り手に渡す }
function TCsheet.GroupSelectedObjs: Boolean;
var
  L: TIntegerDynArray;
  Kids: TCsObjs;
  G: TCsObj;
  K, RC, RR, Lx, Tx, Rx, Bx, C, R, X, Y, At: Integer;
begin
  Result := False;
  L := SelectedObjs;
  if (Length(L) < 2) or not ObjEditable then Exit;
  RC := FData.Objs[L[0]].Col;
  RR := FData.Objs[L[0]].Row;
  for K := 1 to High(L) do
  begin
    RC := Min(RC, FData.Objs[L[K]].Col);
    RR := Min(RR, FData.Objs[L[K]].Row);
  end;
  Kids := nil;
  SetLength(Kids, Length(L));
  for K := 0 to High(L) do
  begin
    Kids[K] := FData.Objs[L[K]].Clone;
    ObjBoxRel(L[K], RC, RR, Lx, Tx, Rx, Bx);
    Kids[K].Col := 0; Kids[K].Row := 0;
    Kids[K].DX := Lx; Kids[K].DY := Tx;
  end;
  G := CsMakeGroup(Kids);
  if G = nil then
  begin
    for K := 0 to High(Kids) do Kids[K].Free;
    Exit;
  end;
  C := RC; R := RR; X := G.DX; Y := G.DY;
  NormalizeAnchor(C, R, X, Y);
  G.Col := C; G.Row := R; G.DX := X; G.DY := Y;
  At := L[High(L)] - (Length(L) - 1);
  FSelObj := -1;
  FSelExtra := nil;
  FData.ReplaceObjs(L, [G], At);
  SyncConnectors;
  SetModified(True);
  FSelObj := At;
  Invalidate;
  Notify(nkSelection);
  Result := True;
end;

function TCsheet.UngroupSelectedObj: Boolean;
var
  I, K, C, R, X, Y: Integer;
  G: TCsObj;
  Kids: TCsObjs;
  Add: array of TCsObj;
begin
  Result := False;
  I := GetSelObj;
  if (I < 0) or not ObjEditable then Exit;
  G := FData.Objs[I];
  if not G.IsGroup or not G.UngroupChildren(Kids) then Exit;
  SetLength(Add, Length(Kids));
  for K := 0 to High(Kids) do
  begin
    C := G.Col; R := G.Row; X := G.DX + Kids[K].DX; Y := G.DY + Kids[K].DY;
    NormalizeAnchor(C, R, X, Y);
    Kids[K].Col := C; Kids[K].Row := R; Kids[K].DX := X; Kids[K].DY := Y;
    Add[K] := Kids[K];
  end;
  FSelObj := -1;
  FSelExtra := nil;
  FData.ReplaceObjs([I], Add, I);
  SyncConnectors;
  SetModified(True);
  FSelObj := I;
  SetLength(FSelExtra, Length(Add) - 1);
  for K := 1 to High(Add) do FSelExtra[K - 1] := I + K;
  Invalidate;
  Notify(nkSelection);
  Result := True;
end;

function TCsheet.GetSelObj: Integer;
begin
  if (FSelObj < 0) or (FSelObj >= FData.ObjCount) then Result := -1 else Result := FSelObj;
end;

procedure TCsheet.SetSelObj(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FData.ObjCount) then AValue := -1;
  if AValue >= 0 then FSelImage := -1;        // 画像と物は、どちらか 1 つだけ選ぶ
  if (AValue <> GetSelObj) or (AValue < 0) then FSelExtra := nil;
  if AValue = GetSelObj then begin FSelObj := AValue; Exit; end;
  FSelObj := AValue;
  Invalidate;
  Notify(nkSelection);          // ボタン列の書式の表示を、選んだ物に合わせる
end;

function TCsheet.ObjFormatActive: Boolean;
begin
  Result := (GetSelObj >= 0) and FData.Objs[GetSelObj].AcceptsFormat;
end;

function TCsheet.CurrentStyle: TCsStyle;
begin
  if FObjEd <> nil then Result := FObjEd.CurrentStyle
  else if ObjFormatActive then Result := FData.Objs[GetSelObj].FormatStyle
  else Result := StyleAt(FActCol, FActRow);
end;

function TCsheet.ClipboardHasObj: Boolean;
begin
  Result := False;
  { 物だけを入れているときだけ。あとから文字やセルをコピーしていれば、そちらが新しい }
  try Result := Clipboard.HasFormat(CsObjClipFormat) and not Clipboard.HasFormat(CF_TEXT); except end;
end;

procedure TCsheet.CopyObj(ACut: Boolean);
var
  I: Integer;
  S: string;
  MS: TMemoryStream;
begin
  I := GetSelObj;
  if I < 0 then Exit;
  S := FData.Objs[I].ToJsonText;
  MS := TMemoryStream.Create;
  try
    if S <> '' then MS.WriteBuffer(S[1], Length(S));
    Clipboard.Clear;
    Clipboard.AddFormat(CsObjClipFormat, MS);
  finally
    MS.Free;
  end;
  if ACut and ObjEditable then
  begin
    DeleteObj(I);
    FSelObj := -1;
    Invalidate;
  end;
end;

{ クリップボードの物を貼る。物を選んでいれば、その位置から少しずらして・選んでいなければ、選んでいるセルの位置へ }
function TCsheet.PasteObj: Boolean;
var
  MS: TMemoryStream;
  S: string;
  O: TCsObj;
begin
  Result := False;
  if FReadOnly or FData.SheetProtected or not ClipboardHasObj then Exit;
  MS := TMemoryStream.Create;
  try
    if not (Clipboard.GetFormat(CsObjClipFormat, MS) and (MS.Size > 0)) then Exit;
    SetLength(S, MS.Size);
    MS.Position := 0;
    MS.ReadBuffer(S[1], MS.Size);
  finally
    MS.Free;
  end;
  try
    O := CsObjFromJsonText(S);
  except
    Exit;
  end;
  O.Name := '';
  if O.IsLineObj then begin O.SetEndLink(0, '', 0); O.SetEndLink(1, '', 0); end;       // 貼った線は、元の物にくっつけない
  if GetSelObj >= 0 then
  begin
    { 物を選んでいるとき：その物の位置から、少しずらして貼る（続けて貼ると、重ならずに並ぶ） }
    O.Col := FData.Objs[GetSelObj].Col;
    O.Row := FData.Objs[GetSelObj].Row;
    O.DX := FData.Objs[GetSelObj].DX + 12;
    O.DY := FData.Objs[GetSelObj].DY + 12;
  end
  else
  begin
    { 物を選んでいないとき：選んでいるセルの位置へ、そのまま貼る }
    O.Col := FActCol;
    O.Row := FActRow;
    O.DX := 0;
    O.DY := 0;
  end;
  SetSelObj(AddObj(O));
  Result := True;
end;

function TCsheet.ObjEditable: Boolean;
begin
  Result := not FReadOnly and not FData.SheetProtected and not (csDesigning in ComponentState) and (FData.ObjCount > 0);
end;

function TCsheet.ObjHandleAt(X, Y: Integer): Integer;
var
  R: TRect;
  I: Integer;
  P, S0, E0: TPoint;
  O: TCsObj;
  Sc, FX, FY: Double;
begin
  Result := -1;
  if GetSelObj < 0 then Exit;
  R := ObjRect(FSelObj);
  if IsRectEmpty(R) then Exit;
  if FData.Objs[FSelObj].IsLineObj then
  begin
    { 線：取っ手は、始点（0）と終点（1）の 2 つ }
    if LinePxEnds(FSelObj, S0, E0) then
    begin
      if (Abs(X - S0.X) <= 6) and (Abs(Y - S0.Y) <= 6) then Exit(0);
      if (Abs(X - E0.X) <= 6) and (Abs(Y - E0.Y) <= 6) then Exit(1);
    end;
    Exit;
  end;
  O := FData.Objs[FSelObj];
  Sc := ObjPaintScale;
  { 変形のつまみ（黄色）と回転のつまみは、大きさの取っ手より先に（重なったら、こちらを引く） }
  for I := 0 to O.AdjHandleCount(O.Width * 0.75, O.Height * 0.75) - 1 do
    if O.AdjHandleFrame(I, O.Width * 0.75, O.Height * 0.75, FX, FY) and
       (Abs(X - (R.Left + Round(FX * Sc))) <= 5) and (Abs(Y - (R.Top + Round(FY * Sc))) <= 5) then Exit(9 + I);
  if O.CanRotate then
  begin
    O.RotHandleFrame(O.Width * 0.75, O.Height * 0.75, FX, FY);
    if (Abs(X - (R.Left + Round(FX * Sc))) <= 5) and (Abs(Y - (R.Top + Round(FY * Sc))) <= 5) then Exit(8);
  end;
  for I := 0 to 7 do
  begin
    P := ObjRotPt(R, CsImgHandlePt(R, I), O.RotDeg);
    if (Abs(X - P.X) <= 4) and (Abs(Y - P.Y) <= 4) then Exit(I);
  end;
end;

function TCsheet.ObjRotPt(const R: TRect; const P: TPoint; ADeg: Double): TPoint;
var
  A, C, S, Cx, Cy: Double;
begin
  if ADeg = 0 then Exit(P);
  A := DegToRad(ADeg);
  C := Cos(A);
  S := Sin(A);
  Cx := (R.Left + R.Right) / 2;
  Cy := (R.Top + R.Bottom) / 2;
  Result := Point(Round(Cx + (P.X - Cx) * C - (P.Y - Cy) * S), Round(Cy + (P.X - Cx) * S + (P.Y - Cy) * C));
end;

function TCsheet.ObjDragRect(X, Y: Integer; AShift: TShiftState): TRect;
var
  Deg: Double;
  DX, DY, Cx0, Cy0, Cx1, Cy1: Double;
  A, C, S: Double;
  Q: TPoint;
  R1: TRect;
  SX, SY: Integer;
begin
  Deg := 0;
  if GetSelObj >= 0 then Deg := FData.Objs[GetSelObj].RotDeg;
  if (Deg = 0) or (FImgHandle < 0) or (FImgHandle >= 8) then Exit(ImgDragRect(X, Y, AShift));
  { 回した物：引いた量を、物の向き（回す前の軸）に直して大きさを変え、中心の動きを画面の向きに戻す }
  A := DegToRad(-Deg);
  C := Cos(A);
  S := Sin(A);
  DX := X - FImgPt0.X;
  DY := Y - FImgPt0.Y;
  Q := Point(FImgPt0.X + Round(DX * C - DY * S), FImgPt0.Y + Round(DX * S + DY * C));
  R1 := ImgDragRect(Q.X, Q.Y, AShift);
  Cx0 := (FImgR0.Left + FImgR0.Right) / 2;
  Cy0 := (FImgR0.Top + FImgR0.Bottom) / 2;
  Cx1 := (R1.Left + R1.Right) / 2 - Cx0;
  Cy1 := (R1.Top + R1.Bottom) / 2 - Cy0;
  A := DegToRad(Deg);
  C := Cos(A);
  S := Sin(A);
  SX := Round(Cx1 * C - Cy1 * S - Cx1);
  SY := Round(Cx1 * S + Cy1 * C - Cy1);
  Result := R1;
  OffsetRect(Result, SX, SY);
end;

procedure TCsheet.ObjHandleDrag(X, Y: Integer; AShift: TShiftState);
var
  Sc: Double;
  O: TCsObj;
  AX, AY, W, H: Double;
begin
  if (GetSelObj < 0) or (FImgHandle < 8) then Exit;
  if FObjPrev = nil then FObjPrev := FData.Objs[GetSelObj].Clone;
  O := FObjPrev;
  Sc := ObjPaintScale;
  W := O.Width * 0.75;
  H := O.Height * 0.75;
  AX := (X - FImgR0.Left) / Sc;
  AY := (Y - FImgR0.Top) / Sc;
  if FImgHandle = 8 then O.SetRotDeg(O.RotFromFrame(AX, AY, W, H, ssShift in AShift))
  else O.SetAdjHandle(FImgHandle - 9, AX, AY, W, H);
end;

{ ずれ（点）がセルの外に出たら、隣のセルに付け直す（隠れた列・行は飛ばす）。画像の ImgDrop と同じ直し方 }
procedure TCsheet.NormalizeAnchor(var ACol, ARow, ADX, ADY: Integer);
begin
  while (ADX < 0) and (ACol > 0) do
  begin
    Dec(ACol);
    if not IsColHidden(ACol) then Inc(ADX, GetColW(ACol));
  end;
  if ADX < 0 then ADX := 0;
  while (ACol < SheetColCount - 1) and (IsColHidden(ACol) or (ADX >= GetColW(ACol))) do
  begin
    if not IsColHidden(ACol) then Dec(ADX, GetColW(ACol));
    Inc(ACol);
  end;
  while (ADY < 0) and (ARow > 0) do
  begin
    Dec(ARow);
    if not IsRowHidden(ARow) then Inc(ADY, GetRowH(ARow));
  end;
  if ADY < 0 then ADY := 0;
  while (ARow < SheetRowCount - 1) and (IsRowHidden(ARow) or (ADY >= GetRowH(ARow))) do
  begin
    if not IsRowHidden(ARow) then Dec(ADY, GetRowH(ARow));
    Inc(ARow);
  end;
end;

{ 物を、点の数だけ動かす・大きさを変える（1 回で元に戻せる）。変わらなければ何もしない }
procedure TCsheet.OffsetObj(AIndex, ADX, ADY, ADW, ADH: Integer);
var
  Old, O: TCsObj;
  C, R, X, Y: Integer;
begin
  Old := Obj(AIndex);
  C := Old.Col; R := Old.Row;
  X := Old.DX + ADX; Y := Old.DY + ADY;
  NormalizeAnchor(C, R, X, Y);
  if (C = Old.Col) and (R = Old.Row) and (X = Old.DX) and (Y = Old.DY) and (ADW = 0) and (ADH = 0) then Exit;
  O := Old.Clone;
  O.Col := C; O.Row := R; O.DX := X; O.DY := Y;
  O.Width := Max(1, Old.Width + ADW);
  O.Height := Max(1, Old.Height + ADH);
  SetObj(AIndex, O);
end;

{ 離した：画面の位置を、セル（左上）とずれ・大きさ（点）に直して、SetObj（1 回で元に戻せる） }
procedure TCsheet.ObjDrop(X, Y: Integer; AShift: TShiftState);
var
  I, NW, NH, K: Integer;
  Old: TCsObj;
  NR: TRect;
  Sel: TIntegerDynArray;

  function Unpx(AValue: Integer): Integer;
  begin
    Result := Round(AValue * 100 / FZoom * 96 / Font.PixelsPerInch);
  end;

begin
  I := GetSelObj;
  if I < 0 then Exit;
  if FImgHandle >= 8 then
  begin
    { 回転・変形のつまみ：見せていた写しを、本物にする（1 回で元に戻せる） }
    if FObjPrev <> nil then
    begin
      Old := FObjPrev;
      FObjPrev := nil;
      SetObj(I, Old);
    end;
    Invalidate;
    Exit;
  end;
  if (Abs(X - FImgPt0.X) < 3) and (Abs(Y - FImgPt0.Y) < 3) then Exit;     // 少しだけは、押しただけ
  if FData.Objs[I].IsLineObj then begin LineDrop(X, Y); Invalidate; Exit; end;
  NR := ObjDragRect(X, Y, AShift);
  Sel := SelectedObjs;
  Old := FData.Objs[I];
  NW := Old.Width;
  NH := Old.Height;
  if FImgHandle >= 0 then
  begin
    NW := Max(1, Unpx(NR.Right - NR.Left));
    NH := Max(1, Unpx(NR.Bottom - NR.Top));
  end;
  if (FImgHandle < 0) and (Length(FSelExtra) > 0) then
  begin
    { 複数を選んでいるとき：全部を、同じだけ動かす（1 回で元に戻せる） }
    BeginGroup;
    try
      for K := 0 to High(Sel) do
        OffsetObj(Sel[K], Unpx(NR.Left - FImgR0.Left), Unpx(NR.Top - FImgR0.Top), 0, 0);
    finally
      EndGroup;
    end;
  end
  else
    OffsetObj(I, Unpx(NR.Left - FImgR0.Left), Unpx(NR.Top - FImgR0.Top), NW - Old.Width, NH - Old.Height);
  Invalidate;
end;

{ 登録した編集を呼ぶ（なければ False） }
function TCsheet.EditObj(AIndex: Integer): Boolean;
var
  K: Integer;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FData.ObjCount) or not ObjEditable then Exit;
  K := CsObjUIIndex(FData.Objs[AIndex].Kind);
  if (K < 0) or not Assigned(GObjUIs[K].Edit) then Exit;
  GObjUIs[K].Edit(Self, AIndex);
  Result := True;
end;

{ ダブルクリック：登録したダブルクリックの処理、なければ編集 }
function TCsheet.ObjDblClick(AIndex: Integer): Boolean;
var
  K: Integer;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FData.ObjCount) or not ObjEditable then Exit;
  if FObjEd <> nil then Exit(True);
  if BeginObjEdit(AIndex) then Exit(True);         // 図の上での編集（登録があれば）
  K := CsObjUIIndex(FData.Objs[AIndex].Kind);
  if K < 0 then Exit;
  if Assigned(GObjUIs[K].DblClick) then
  begin
    GObjUIs[K].DblClick(Self, AIndex);
    Result := True;
  end
  else
    Result := EditObj(AIndex);
end;

{ 物を選んでいるときのキー。Delete・BackSpace で消す、矢印で 1 点動かす（Shift なら大きさ）、Esc でやめる、
  Enter で編集。ほかのキーは、選ぶのをやめて、ふつうに }
function TCsheet.ObjKey(var AKey: Word; AShift: TShiftState): Boolean;
var
  I, DX, DY: Integer;
begin
  Result := False;
  I := GetSelObj;
  if I < 0 then Exit;
  case AKey of
    VK_DELETE, VK_BACK:
      begin
        if ObjEditable then DeleteSelectedObjs;
        FSelObj := -1;
        Invalidate;
        AKey := 0;
        Result := True;
      end;
    VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN:
      begin
        DX := 0; DY := 0;
        case AKey of
          VK_LEFT: DX := -1;
          VK_RIGHT: DX := 1;
          VK_UP: DY := -1;
          VK_DOWN: DY := 1;
        end;
        if ObjEditable then
          if ssShift in AShift then OffsetObj(I, 0, 0, DX, DY)
          else OffsetObj(I, DX, DY, 0, 0);
        AKey := 0;
        Result := True;
      end;
    Ord('C'), Ord('X'):
      if ssCtrl in AShift then
      begin
        CopyObj(AKey = Ord('X'));
        AKey := 0;
        Result := True;
      end
      else SetSelObj(-1);
    Ord('V'):
      if ssCtrl in AShift then
      begin
        if not PasteObj then Paste(pmAll);
        AKey := 0;
        Result := True;
      end
      else SetSelObj(-1);
    Ord('G'):
      if ssCtrl in AShift then
      begin
        if ssShift in AShift then UngroupSelectedObj else GroupSelectedObjs;
        AKey := 0;
        Result := True;
      end
      else SetSelObj(-1);
    VK_RETURN:
      begin
        if not BeginObjEdit(I) then EditObj(I);
        AKey := 0;
        Result := True;
      end;
    VK_ESCAPE:
      begin
        SetSelObj(-1);
        AKey := 0;
        Result := True;
      end;
    VK_SHIFT, VK_CONTROL, VK_MENU: ;
  else
    SetSelObj(-1);
  end;
end;

{ 1 点あたりの画素（描く先の Scale は、1 ポイントあたり） }
function TCsheet.ObjPaintScale: Double;
begin
  Result := FZoom / 100 * Font.PixelsPerInch / 72;
end;

{ 物を 1 つ描く（画面の位置 ARect に）。種類の Paint の中の失敗は、描かないだけにする }
procedure TCsheet.PaintObjAt(ACanvas: TCanvas; AIndex: Integer; const ARect: TRect);
var
  P: TCsLclPainter;
  O: TCsObj;
begin
  O := FData.Objs[AIndex];
  if (AIndex = GetSelObj) and (FObjPrev <> nil) and (FDrag = cdObj) then O := FObjPrev;     // つまみを引いている間は、写しを描く
  if (FObjEd <> nil) and (AIndex = FObjEdIdx) then O := FObjEd.PaintObj;                   // 図の上で編集している間は、編集中の写し
  P := TCsLclPainter.Create(ACanvas, ARect.Left, ARect.Top, ObjPaintScale);
  try
    P.DefaultFontName := Font.Name;
    try
      O.Paint(P, CsRectF(0, 0, O.Width * 0.75, O.Height * 0.75), FData.GetBook(True));   // グラフなどが値を集めるので、ブックのないシートにも、自分のブックを作る
    except
      { 描けない物は、描かない（シートの描き直しを止めない） }
    end;
  finally
    P.Free;
  end;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Pen.Width := 1;
  ACanvas.Brush.Style := bsSolid;
  if (FObjEd <> nil) and (AIndex = FObjEdIdx) then FObjEd.PaintOverlay(ACanvas, ARect, ObjPaintScale);
end;

{ ---------- 印刷の設定（S1。中身はデータ層） ---------- }

function TCsheet.GetPageSetup: TCsPageSetup;
begin
  Result := FData.PageSetup;
end;

procedure TCsheet.SetPageSetup(const AValue: TCsPageSetup);
begin
  if CsSamePageSetup(FData.PageSetup, AValue) then Exit;
  FData.SetPageSetup(AValue);
  SetModified(True);
end;

function TCsheet.PrintArea: string;
begin
  Result := FData.PrintArea;
end;

procedure TCsheet.SetPrintArea(const ARef: string);
begin
  FData.SetPrintArea(ARef);
  SetModified(True);
end;

function TCsheet.PrintTitles: string;
begin
  Result := FData.PrintTitles;
end;

procedure TCsheet.SetPrintTitles(const ARef: string);
begin
  FData.SetPrintTitles(ARef);
  SetModified(True);
end;

{ ---------- 右クリックのメニュー ---------- }

const
  CsObjMenuEdit = 1; CsObjMenuFront = 2; CsObjMenuBack = 3; CsObjMenuDelete = 4;
  CsObjMenuForward = 5; CsObjMenuBackward = 6; CsObjMenuGroup = 7; CsObjMenuUngroup = 8;

procedure TCsheet.ObjMenuClick(Sender: TObject);
var
  I: Integer;
begin
  HideMiniBar(True);
  I := GetSelObj;
  if I < 0 then Exit;
  case (Sender as TMenuItem).Tag of
    CsObjMenuEdit: EditObj(I);
    CsObjMenuFront: ZOrderObj(I, 3);
    CsObjMenuBack: ZOrderObj(I, 0);
    CsObjMenuForward: ZOrderObj(I, 2);
    CsObjMenuBackward: ZOrderObj(I, 1);
    CsObjMenuGroup: GroupSelectedObjs;
    CsObjMenuUngroup: UngroupSelectedObj;
    CsObjMenuDelete:
      begin
        DeleteSelectedObjs;
        FSelObj := -1;
      end;
  end;
end;

procedure TCsheet.SheetCmdClick(Sender: TObject);
begin
  HideMiniBar(True);
  CsRunSheetCommand((Sender as TMenuItem).Tag, Self);
end;

{ 登録した命令を、組ごとの子のメニューにして足す }
procedure TCsheet.AddSheetCmdItems(AMenu: TPopupMenu);
var
  I, K: Integer;
  Groups: array of string;
  Sub, It: TMenuItem;
  Found: Boolean;
begin
  if Length(GSheetCmds) = 0 then Exit;
  Groups := nil;
  for I := 0 to High(GSheetCmds) do
  begin
    Found := False;
    for K := 0 to High(Groups) do
      if Groups[K] = GSheetCmds[I].Group then Found := True;
    if not Found then
    begin
      SetLength(Groups, Length(Groups) + 1);
      Groups[High(Groups)] := GSheetCmds[I].Group;
    end;
  end;
  It := TMenuItem.Create(AMenu); It.Caption := '-'; AMenu.Items.Add(It);
  for K := 0 to High(Groups) do
  begin
    if Groups[K] = '' then Sub := nil
    else
    begin
      Sub := TMenuItem.Create(AMenu);
      Sub.Caption := Groups[K];
      AMenu.Items.Add(Sub);
    end;
    for I := 0 to High(GSheetCmds) do
      if GSheetCmds[I].Group = Groups[K] then
      begin
        It := TMenuItem.Create(AMenu);
        It.Caption := GSheetCmds[I].Caption;
        It.Hint := GSheetCmds[I].Hint;
        It.Tag := I;
        It.OnClick := @SheetCmdClick;
        It.Enabled := not Assigned(GSheetCmds[I].Enabled) or GSheetCmds[I].Enabled(Self);
        if Sub <> nil then Sub.Add(It) else AMenu.Items.Add(It);
      end;
  end;
end;

{ 物の上の右クリックで出すメニュー：編集（登録していれば）・重なりの順・削除・登録した命令 }
function TCsheet.BuildObjMenu: TPopupMenu;
var
  It, Sub: TMenuItem;
  K: Integer;
  ImgUp, ImgDown: Boolean;

  function Add(AParent: TMenuItem; const ACaption: string; ATag: Integer; AEnabled: Boolean = True): TMenuItem;
  begin
    Result := TMenuItem.Create(FCtxMenu);
    Result.Caption := ACaption;
    Result.Tag := ATag;
    Result.OnClick := @ObjMenuClick;
    Result.Enabled := AEnabled;
    if AParent <> nil then AParent.Add(Result) else FCtxMenu.Items.Add(Result);
  end;

begin
  FreeAndNil(FCtxMenu);
  FCtxMenu := TPopupMenu.Create(Self);
  Result := FCtxMenu;
  K := -1;
  if GetSelObj >= 0 then K := CsObjUIIndex(FData.Objs[FSelObj].Kind);
  if (K >= 0) and Assigned(GObjUIs[K].Edit) then
  begin
    Add(nil, rsEdit, CsObjMenuEdit);
    It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  end;
  Sub := TMenuItem.Create(Result);
  Sub.Caption := rsORder;
  Result.Items.Add(Sub);
  ImgUp := False;
  ImgDown := False;
  for K := 0 to FData.ImageCount - 1 do
    if Min(FData.Images[K].Layer, FData.ObjCount) > FSelObj then ImgUp := True else ImgDown := True;
  Add(Sub, rsBringToFRont, CsObjMenuFront, (FSelObj < FData.ObjCount - 1) or ImgUp);
  Add(Sub, rsBringForward, CsObjMenuForward, (FSelObj < FData.ObjCount - 1) or ImgUp);
  Add(Sub, rsSendToBacK, CsObjMenuBack, (FSelObj > 0) or ImgDown);
  Add(Sub, rsSendBackward, CsObjMenuBackward, (FSelObj > 0) or ImgDown);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  Add(nil, rsGroupObjs, CsObjMenuGroup, Length(SelectedObjs) >= 2);
  Add(nil, rsUngroupObj, CsObjMenuUngroup, (GetSelObj >= 0) and FData.Objs[FSelObj].IsGroup);
  It := TMenuItem.Create(Result); It.Caption := '-'; Result.Items.Add(It);
  Add(nil, rsDelete3, CsObjMenuDelete);
  AddSheetCmdItems(Result);
end;

{ 物の上の右クリック（物があれば True。選んで、メニューを出す） }
function TCsheet.ObjRightClick(X, Y: Integer): Boolean;
var
  I: Integer;
  M: TPopupMenu;
  P: TPoint;
begin
  Result := False;
  if not ObjEditable then Exit;
  I := ObjAt(X, Y);
  if I < 0 then Exit;
  Result := True;
  SetSelObj(I);
  if PopupMenu <> nil then Exit;               // PopupMenu を設定していれば、LCL が出す
  if not FCellMenu then Exit;
  M := BuildObjMenu;
  if Assigned(FOnCellMenuPopup) then FOnCellMenuPopup(Self, M);
  P := ClientToScreen(Point(X, Y));
  M.PopUp(P.X, P.Y);
end;

{ ---------- ボタン列（TCsheetToolbar）：登録した命令のボタン ---------- }

procedure TCsheetToolbar.SheetCmdClick(Sender: TObject);
begin
  CsRunSheetCommand((Sender as TComponent).Tag, FBinder.FSheet);
end;

{ 「図形：四角」のように「：」で区切った命令は、「図形」の▼のメニューにまとめる。ほかは、1 つのボタン }
procedure TCsheetToolbar.SheetCmdDrop(Sender: TObject);
var
  B: TSpeedButton;
  M: TPopupMenu;
  I, C: Integer;
  P: TPoint;
begin
  B := Sender as TSpeedButton;
  M := B.PopupMenu;
  if M = nil then Exit;
  for I := 0 to M.Items.Count - 1 do
  begin
    C := M.Items[I].Tag;
    M.Items[I].Enabled := (FBinder.FSheet <> nil) and (not Assigned(GSheetCmds[C].Enabled) or GSheetCmds[C].Enabled(FBinder.FSheet));
  end;
  P := B.ClientToScreen(Point(0, B.Height));
  M.PopUp(P.X, P.Y);
end;

function TCsBinder.AddObjMenu(AParent: TWinControl; X, Y: Integer; const AHead: string; AIcon: TCsIcon): Integer;
var
  B: TCsToolButton;
  M: TPopupMenu;
  I: Integer;
  It: TMenuItem;
  T: string;
begin
  Result := X;
  M := nil;
  B := nil;
  for I := 0 to High(GSheetCmds) do
  begin
    T := StringReplace(GSheetCmds[I].Caption, '&', '', [rfReplaceAll]);
    if Pos(AHead + '：', T) <> 1 then Continue;
    if B = nil then
    begin
      B := Btn(AParent, X, Y, CsScaleUI(CsMenuBtnW), AIcon, AHead);
      B.Drop := True;
      M := NewMenu(B);
      B.PopupMenu := M;
      B.OnClick := @ObjMenuDrop;
    end;
    It := TMenuItem.Create(M);
    It.Caption := UTF8Copy(GSheetCmds[I].Caption, UTF8Length(AHead) + 2, MaxInt);
    It.Hint := GSheetCmds[I].Hint;
    It.Tag := I;
    It.OnClick := @ObjMenuClick;
    M.Items.Add(It);
  end;
  if B <> nil then Result := X + B.Width;
end;

procedure TCsBinder.ObjMenuDrop(Sender: TObject);
var
  B: TSpeedButton;
  I, C: Integer;
  P: TPoint;
begin
  B := Sender as TSpeedButton;
  if (FSheet = nil) or (B.PopupMenu = nil) then Exit;
  for I := 0 to B.PopupMenu.Items.Count - 1 do
  begin
    C := B.PopupMenu.Items[I].Tag;
    B.PopupMenu.Items[I].Enabled := not Assigned(GSheetCmds[C].Enabled) or GSheetCmds[C].Enabled(FSheet);
  end;
  P := B.ClientToScreen(Point(0, B.Height));
  B.PopupMenu.PopUp(P.X, P.Y);
end;

procedure TCsBinder.ObjMenuClick(Sender: TObject);
var
  Sh: TCsheet;
begin
  Sh := FSheet;
  if Sh = nil then Exit;
  if Owner is TCsMiniBar then Sh.HideMiniBar(True);
  CsRunSheetCommand((Sender as TMenuItem).Tag, Sh);
end;

procedure TCsheetToolbar.AddSheetCmdGroups;
var
  I, K, G, W, P: Integer;
  Groups, Heads: array of string;
  Found: Boolean;
  B, B0: TSpeedButton;
  TB: TCsToolButton;
  M: TPopupMenu;
  It: TMenuItem;
  T, Head: string;
  Ic: TCsIcon;
begin
  Groups := nil;
  for I := 0 to High(GSheetCmds) do
  begin
    Found := False;
    for K := 0 to High(Groups) do
      if Groups[K] = GSheetCmds[I].Group then Found := True;
    if not Found then
    begin
      SetLength(Groups, Length(Groups) + 1);
      Groups[High(Groups)] := GSheetCmds[I].Group;
    end;
  end;
  for K := 0 to High(Groups) do
  begin
    G := AddGroup;
    for I := 0 to High(GSheetCmds) do
      if GSheetCmds[I].Group = Groups[K] then
      begin
        T := StringReplace(GSheetCmds[I].Caption, '&', '', [rfReplaceAll]);
        P := Pos('：', T);
        if P > 0 then
        begin
          { 「頭：名前」。同じ頭の命令は、最初の 1 つのところに、まとめて 1 つの▼のボタンにする }
          Head := UTF8Copy(T, 1, P - 1);
          Found := False;
          for W := 0 to High(Heads) do
            if Heads[W] = Groups[K] + '/' + Head then Found := True;
          if Found then Continue;
          SetLength(Heads, Length(Heads) + 1);
          Heads[High(Heads)] := Groups[K] + '/' + Head;
          if Head = '図形' then Ic := ciShape
          else if Head = 'グラフ' then Ic := ciChart
          else Ic := ciInsert;
          B0 := AddButton(G, '', Head, nil, CsScaleUI(CsMenuBtnW));
          TB := TCsToolButton.Create(Self);
          TB.Parent := B0.Parent;
          TB.BoundsRect := B0.BoundsRect;
          TB.Icon := Ic;
          TB.Drop := True;
          TB.Hint := Head;
          TB.OnClick := @SheetCmdDrop;
          B0.Free;
          M := TPopupMenu.Create(TB);
          for W := 0 to High(GSheetCmds) do
            if (GSheetCmds[W].Group = Groups[K]) and (Pos(Head + '：', StringReplace(GSheetCmds[W].Caption, '&', '', [rfReplaceAll])) = 1) then
            begin
              It := TMenuItem.Create(M);
              It.Caption := UTF8Copy(GSheetCmds[W].Caption, UTF8Length(Head) + 2, MaxInt);
              It.Hint := GSheetCmds[W].Hint;
              It.Tag := W;
              It.OnClick := @SheetCmdClick;
              M.Items.Add(It);
            end;
          TB.PopupMenu := M;
        end
        else if Pos('印刷プレビュー', T) = 1 then
          AddButton(G, ciPrintPreview, GSheetCmds[I].Hint, @SheetCmdClick).Tag := I
        else
        begin
          W := Max(CsScaleUI(CsBtnW), CsScaleUI(14 + 13 * UTF8Length(T)));
          B := AddButton(G, T, GSheetCmds[I].Hint, @SheetCmdClick, W);
          B.Tag := I;
        end;
      end;
  end;
end;

{ ---------- 線の端点・他の物へのくっつけ ---------- }

{ 列 AFrom から ATo の手前までの幅の合計（点。隠れた列は 0。ATo が手前なら負） }
function TCsheet.SpanCols(AFrom, ATo: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  if ATo >= AFrom then
  begin
    for K := AFrom to ATo - 1 do
      if not IsColHidden(K) then Inc(Result, GetColW(K));
  end
  else
    for K := ATo to AFrom - 1 do
      if not IsColHidden(K) then Dec(Result, GetColW(K));
end;

function TCsheet.SpanRows(AFrom, ATo: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  if ATo >= AFrom then
  begin
    for K := AFrom to ATo - 1 do
      if not IsRowHidden(K) then Inc(Result, GetRowH(K));
  end
  else
    for K := ATo to AFrom - 1 do
      if not IsRowHidden(K) then Dec(Result, GetRowH(K));
end;

{ 物の枠（点）。セル（ARefC, ARefR）の左上が原点 }
procedure TCsheet.ObjBoxRel(AIdx, ARefC, ARefR: Integer; out L, T, R, B: Integer);
begin
  with FData.Objs[AIdx] do
  begin
    L := SpanCols(ARefC, Col) + DX;
    T := SpanRows(ARefR, Row) + DY;
    R := L + Width;
    B := T + Height;
  end;
end;

{ 前の版の 4 辺の番号（負。-1 上・-2 右・-3 下・-4 左）を、その物の接続点（規格の並び）に直す。向きが一番近い接続点。正の番号は、そのまま }
function TCsheet.ResolveSite(AIdx, ASite: Integer): Integer;
const
  SideAng: array[1..4] of Double = (270, 0, 90, 180);
var
  O: TCsObj;
  K: Integer;
  X, Y, Ang, D, Best: Double;
begin
  if ASite >= 0 then Exit(ASite);
  O := FData.Objs[AIdx];
  Result := 1;
  Best := 1E9;
  for K := 1 to O.SiteCount(O.Width * 0.75, O.Height * 0.75) do
    if O.SitePos(K, O.Width * 0.75, O.Height * 0.75, X, Y, Ang) then
    begin
      D := Abs(Ang - SideAng[-ASite]);
      if D > 180 then D := 360 - D;
      if D < Best - 1e-9 then begin Best := D; Result := K; end;
    end;
end;

{ 接続点の位置（点。セル（ARefC, ARefR）の左上が原点）。番号は、物の接続点（1 から。規格の並び） }
function TCsheet.SitePtRel(AIdx, ASite, ARefC, ARefR: Integer): TPoint;
var
  L, T, R, B: Integer;
  O: TCsObj;
  X, Y, Ang: Double;
begin
  ObjBoxRel(AIdx, ARefC, ARefR, L, T, R, B);
  O := FData.Objs[AIdx];
  if O.SitePos(ResolveSite(AIdx, ASite), O.Width * 0.75, O.Height * 0.75, X, Y, Ang) then
    Result := Point(L + Round(X / 0.75), T + Round(Y / 0.75))
  else
    Result := Point((L + R) div 2, (T + B) div 2);
end;

{ 接続点の向き（度。回転・反転のあと） }
function TCsheet.SiteAng(AIdx, ASite: Integer; out AAng: Double): Boolean;
var
  O: TCsObj;
  X, Y: Double;
begin
  O := FData.Objs[AIdx];
  Result := O.SitePos(ResolveSite(AIdx, ASite), O.Width * 0.75, O.Height * 0.75, X, Y, AAng);
end;

{ 接続点の位置（画面）と、向き（度） }
function TCsheet.SitePx(AIdx, ASite: Integer; out APt: TPoint; out AAng: Double): Boolean;
var
  Rc: TRect;
  O: TCsObj;
  X, Y: Double;
  Sc: Double;
begin
  Result := False;
  APt := Point(0, 0);
  AAng := 0;
  if (AIdx < 0) or (AIdx >= FData.ObjCount) then Exit;
  Rc := ObjRect(AIdx);
  if IsRectEmpty(Rc) then Exit;
  O := FData.Objs[AIdx];
  Sc := ObjPaintScale;
  if not O.SitePos(ResolveSite(AIdx, ASite), O.Width * 0.75, O.Height * 0.75, X, Y, AAng) then Exit;
  APt := Point(Rc.Left + Round(X * Sc), Rc.Top + Round(Y * Sc));
  Result := True;
end;

function TCsheet.FindObjByName(const AName: string; AExclude: Integer): Integer;
var
  I: Integer;
begin
  Result := -1;
  if AName = '' then Exit;
  for I := 0 to FData.ObjCount - 1 do
    if (I <> AExclude) and (FData.Objs[I].Name = AName) then Exit(I);
end;

{ くっつけられる物に、名前がなければ、付ける（Object1・Object2 …） }
procedure TCsheet.EnsureObjName(AIdx: Integer);
var
  N: Integer;
  Nm: string;
begin
  if FData.Objs[AIdx].Name <> '' then Exit;
  N := 1;
  repeat
    Nm := 'Object' + IntToStr(N);
    Inc(N);
  until FindObjByName(Nm, -1) < 0;
  FData.Objs[AIdx].Name := Nm;
end;

{ 線の始点（0）・終点（1）。線の左上のセルが原点の点 }
procedure TCsheet.LineEndsRel(AObj: TCsObj; out X0, Y0, X1, Y1: Integer);
var
  FH, FV: Boolean;
begin
  AObj.EndsFlip(FH, FV);
  if FH then begin X0 := AObj.DX + AObj.Width; X1 := AObj.DX; end
  else begin X0 := AObj.DX; X1 := AObj.DX + AObj.Width; end;
  if FV then begin Y0 := AObj.DY + AObj.Height; Y1 := AObj.DY; end
  else begin Y0 := AObj.DY; Y1 := AObj.DY + AObj.Height; end;
end;

{ 始点・終点の位置から、線の枠と向きを決める（点は、AObj の左上のセルが原点） }
procedure TCsheet.LineSetEnds(AObj: TCsObj; X0, Y0, X1, Y1: Integer);
var
  C, R, X, Y: Integer;
begin
  C := AObj.Col; R := AObj.Row;
  X := Min(X0, X1); Y := Min(Y0, Y1);
  NormalizeAnchor(C, R, X, Y);
  AObj.Col := C; AObj.Row := R; AObj.DX := X; AObj.DY := Y;
  AObj.Width := Max(1, Abs(X1 - X0));
  AObj.Height := Max(1, Abs(Y1 - Y0));
  AObj.SetEndsFlip(X0 > X1, Y0 > Y1);
end;

{ 線の始点・終点の、画面の位置 }
function TCsheet.LinePxEnds(AIdx: Integer; out S0, E0: TPoint): Boolean;
var
  R: TRect;
  FH, FV: Boolean;
begin
  Result := False;
  if (AIdx < 0) or (AIdx >= FData.ObjCount) then Exit;
  if not FData.Objs[AIdx].EndsFlip(FH, FV) then Exit;
  R := ObjRect(AIdx);
  if IsRectEmpty(R) then Exit;
  if FH then begin S0.X := R.Right; E0.X := R.Left; end else begin S0.X := R.Left; E0.X := R.Right; end;
  if FV then begin S0.Y := R.Bottom; E0.Y := R.Top; end else begin S0.Y := R.Top; E0.Y := R.Bottom; end;
  { 幅（高さ）が 1 点の線は、まっすぐ }
  if FData.Objs[AIdx].Height <= 1 then begin S0.Y := R.Top; E0.Y := R.Top; end;
  if FData.Objs[AIdx].Width <= 1 then begin S0.X := R.Left; E0.X := R.Left; end;
  Result := True;
end;

function TCsheet.SegDist2(const P, A, B: TPoint): Double;
var
  DX, DY, L2, T: Double;
begin
  DX := B.X - A.X; DY := B.Y - A.Y;
  L2 := DX * DX + DY * DY;
  if L2 = 0 then T := 0
  else T := EnsureRange(((P.X - A.X) * DX + (P.Y - A.Y) * DY) / L2, 0, 1);
  Result := Sqr(P.X - (A.X + T * DX)) + Sqr(P.Y - (A.Y + T * DY));
end;

{ 点（画面）の近くの、線でない物の接続点。あれば、その物・接続点・画面の位置 }
function TCsheet.SnapSite(X, Y, AExclude: Integer; out AObj, ASite: Integer; out APt: TPoint): Boolean;
var
  K, S: Integer;
  Rc, Rg: TRect;
  P: TPoint;
  Ang, D, Best: Double;
begin
  Result := False;
  AObj := -1; ASite := 0; APt := Point(0, 0);
  Best := Sqr(Px(24) * 1.0);
  for K := FData.ObjCount - 1 downto 0 do
  begin
    if (K = AExclude) or FData.Objs[K].IsLineObj then Continue;
    Rc := ObjRect(K);
    if IsRectEmpty(Rc) then Continue;
    Rg := Rc;
    InflateRect(Rg, Px(10), Px(10));
    if not PtInRect(Rg, Point(X, Y)) and (FData.Objs[K].RotDeg = 0) then Continue;
    for S := 1 to FData.Objs[K].SiteCount(FData.Objs[K].Width * 0.75, FData.Objs[K].Height * 0.75) do
    begin
      if not SitePx(K, S, P, Ang) then Continue;
      D := Sqr(X - P.X * 1.0) + Sqr(Y - P.Y * 1.0);
      if D < Best then
      begin
        Best := D; AObj := K; ASite := S; APt := P; Result := True;
      end;
    end;
  end;
end;

{ 引いている間の、吸い付き先の更新（線の端を引くときだけ） }
procedure TCsheet.LineMoveUpdate(X, Y: Integer);
begin
  FLineP := Point(X, Y);
  FLineSnapObj := -1; FLineSnapSite := 0;
  if FImgHandle >= 0 then
    if not SnapSite(X, Y, GetSelObj, FLineSnapObj, FLineSnapSite, FLineSnapPt) then
    begin
      FLineSnapObj := -1; FLineSnapSite := 0;
    end;
end;

{ 線を離した：端を引いたなら、その端を動かす（接続点の近くなら、その物にくっつける）。
  線を動かしたなら、両端のくっつけは外す。1 回で元に戻せる }
procedure TCsheet.LineDrop(X, Y: Integer);
var
  I, SObj, SSite, X0, Y0, X1, Y1, NPX, NPY: Integer;
  O: TCsObj;
  SP: TPoint;
  DXp, DYp: Double;
begin
  I := GetSelObj;
  if I < 0 then Exit;
  O := FData.Objs[I].Clone;
  LineEndsRel(O, X0, Y0, X1, Y1);
  DXp := (X - FImgPt0.X) * 100 / FZoom * 96 / Font.PixelsPerInch;
  DYp := (Y - FImgPt0.Y) * 100 / FZoom * 96 / Font.PixelsPerInch;
  if FImgHandle < 0 then
  begin
    O.SetEndLink(0, '', 0);
    O.SetEndLink(1, '', 0);
    LineSetEnds(O, X0 + Round(DXp), Y0 + Round(DYp), X1 + Round(DXp), Y1 + Round(DYp));
  end
  else
  begin
    if FImgHandle = 0 then begin NPX := X0; NPY := Y0; end else begin NPX := X1; NPY := Y1; end;
    if SnapSite(X, Y, I, SObj, SSite, SP) then
    begin
      EnsureObjName(SObj);
      SP := SitePtRel(SObj, SSite, O.Col, O.Row);
      NPX := SP.X; NPY := SP.Y;
      O.SetEndLink(FImgHandle, FData.Objs[SObj].Name, SSite);
    end
    else
    begin
      NPX := NPX + Round(DXp); NPY := NPY + Round(DYp);
      O.SetEndLink(FImgHandle, '', 0);
    end;
    if FImgHandle = 0 then LineSetEnds(O, NPX, NPY, X1, Y1) else LineSetEnds(O, X0, Y0, NPX, NPY);
  end;
  FLineSnapObj := -1; FLineSnapSite := 0;
  SetObj(I, O);
end;

{ 線の端を、くっつけた物の接続点に合わせる（物を動かした・消した・大きさを変えたあと）。
  くっつけた物がなくなっていれば、くっつけを外す。結果は、線の位置から求まるので、元に戻す記録は残さない }
procedure TCsheet.SyncConnectors;
var
  I, J, E, St: Integer;
  L: TCsObj;
  Nm: string;
  X, Y: array[0..1] of Integer;
  P: TPoint;
  Vert: Integer;
  Ang: Double;
begin
  for I := 0 to FData.ObjCount - 1 do
  begin
    L := FData.Objs[I];
    if not L.IsLineObj then Continue;
    Vert := -1;
    if not (L.GetEndLink(0, Nm, St) or L.GetEndLink(1, Nm, St)) then Continue;
    LineEndsRel(L, X[0], Y[0], X[1], Y[1]);
    for E := 0 to 1 do
      if L.GetEndLink(E, Nm, St) then
      begin
        J := FindObjByName(Nm, I);
        if (J < 0) or FData.Objs[J].IsLineObj then L.SetEndLink(E, '', 0)
        else
        begin
          if St < 0 then begin St := ResolveSite(J, St); L.SetEndLink(E, Nm, St); end;      // 前の版の番号を、規格の並びに直す
          P := SitePtRel(J, St, L.Col, L.Row);
          X[E] := P.X; Y[E] := P.Y;
          if (Vert < 0) and SiteAng(J, St, Ang) then
            if ((Ang > 45) and (Ang < 135)) or ((Ang > 225) and (Ang < 315)) then Vert := 1 else Vert := 0;
        end;
      end;
    if Vert >= 0 then L.SetConnVert(Vert = 1);
    LineSetEnds(L, X[0], Y[0], X[1], Y[1]);
  end;
end;

{ 選んでいる物の枠と取っ手（大きさ 8 個・回転のつまみ・変形のつまみ）。回した物は、回した向きに描く。Rc は、回す前の枠（画面） }
procedure TCsheet.PaintObjSel(ACanvas: TCanvas; K: Integer; const Rc: TRect);
var
  O: TCsObj;
  I, N: Integer;
  Pt, C0: TPoint;
  Sc, FX, FY: Double;
  Q: array[0..3] of TPoint;
begin
  O := FData.Objs[K];
  Sc := ObjPaintScale;
  Q[0] := ObjRotPt(Rc, Point(Rc.Left, Rc.Top), O.RotDeg);
  Q[1] := ObjRotPt(Rc, Point(Rc.Right, Rc.Top), O.RotDeg);
  Q[2] := ObjRotPt(Rc, Point(Rc.Right, Rc.Bottom), O.RotDeg);
  Q[3] := ObjRotPt(Rc, Point(Rc.Left, Rc.Bottom), O.RotDeg);
  ACanvas.Brush.Style := bsClear;
  ACanvas.Pen.Color := $00707070;
  ACanvas.Pen.Style := psSolid;
  ACanvas.Polygon(Q);
  ACanvas.Brush.Style := bsSolid;
  ACanvas.Brush.Color := clWhite;
  for I := 0 to 7 do
  begin
    Pt := ObjRotPt(Rc, CsImgHandlePt(Rc, I), O.RotDeg);
    ACanvas.Rectangle(Pt.X - 3, Pt.Y - 3, Pt.X + 4, Pt.Y + 4);
  end;
  if O.CanRotate then
  begin
    O.RotHandleFrame(O.Width * 0.75, O.Height * 0.75, FX, FY);
    Pt := Point(Rc.Left + Round(FX * Sc), Rc.Top + Round(FY * Sc));
    C0 := ObjRotPt(Rc, Point((Rc.Left + Rc.Right) div 2, Rc.Top), O.RotDeg);
    ACanvas.MoveTo(C0.X, C0.Y);
    ACanvas.LineTo(Pt.X, Pt.Y);
    ACanvas.Brush.Color := $0050C050;
    ACanvas.Ellipse(Pt.X - 5, Pt.Y - 5, Pt.X + 6, Pt.Y + 6);
  end;
  N := O.AdjHandleCount(O.Width * 0.75, O.Height * 0.75);
  for I := 0 to N - 1 do
    if O.AdjHandleFrame(I, O.Width * 0.75, O.Height * 0.75, FX, FY) then
    begin
      Pt := Point(Rc.Left + Round(FX * Sc), Rc.Top + Round(FY * Sc));
      ACanvas.Brush.Color := $0000D0FF;
      ACanvas.Polygon([Point(Pt.X, Pt.Y - 5), Point(Pt.X + 5, Pt.Y), Point(Pt.X, Pt.Y + 5), Point(Pt.X - 5, Pt.Y)]);
    end;
  ACanvas.Brush.Color := clWhite;
end;
