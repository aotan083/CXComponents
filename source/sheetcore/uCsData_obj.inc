{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData.pas の一部（実装部を、分けたもの。uCsData.pas から {$I} で取り込む。単独ではコンパイルしない）。
  拡張 S1（設計書 TCsheet_Extension_Design.md 3.2・3.3）：浮かぶ物（図形・グラフの土台）と、印刷の設定。
  試験は TCsheet_TestSpec.md 46 章（OB・PS）。 }

{ ---------- 浮かぶ物の種類の登録 ---------- }

var
  GObjKinds: TStringList = nil;        // 種類の名前 → クラス（Objects に TCsObjClass）

var
  GGroupMaker: TCsGroupMaker = nil;

procedure CsRegisterGroupMaker(AMaker: TCsGroupMaker);
begin
  GGroupMaker := AMaker;
end;

function CsMakeGroup(const AChildren: TCsObjs): TCsObj;
begin
  if Assigned(GGroupMaker) then Result := GGroupMaker(AChildren) else Result := nil;
end;

procedure CsRegisterObjKind(const AKind: string; AClass: TCsObjClass);
var
  I: Integer;
begin
  if GObjKinds = nil then
  begin
    GObjKinds := TStringList.Create;
    GObjKinds.CaseSensitive := False;
  end;
  I := GObjKinds.IndexOf(AKind);
  if I >= 0 then GObjKinds.Objects[I] := TObject(AClass)
  else GObjKinds.AddObject(AKind, TObject(AClass));
end;

function CsFindObjKind(const AKind: string): TCsObjClass;
var
  I: Integer;
begin
  Result := nil;
  if GObjKinds = nil then Exit;
  I := GObjKinds.IndexOf(AKind);
  if I >= 0 then Result := TCsObjClass(GObjKinds.Objects[I]);
end;

function CsObjFromJson(AObj: TJSONObject): TCsObj;
var
  C: TCsObjClass;
begin
  C := CsFindObjKind(AObj.Get('kind', ''));
  if C = nil then Result := TCsObjRaw.Create else Result := C.Create;
  try
    Result.LoadJson(AObj);
  except
    Result.Free;
    raise;
  end;
end;

function CsObjFromJsonText(const S: string): TCsObj;
var
  D: TJSONData;
begin
  D := GetJSON(S);
  try
    if not (D is TJSONObject) then raise ECsFormat.Create(rsObjectJSONIsNotAnObject);
    Result := CsObjFromJson(TJSONObject(D));
  finally
    D.Free;
  end;
end;

{ ---------- TCsObj（土台） ---------- }

constructor TCsObj.Create;
begin
  inherited Create;
  Width := 160;
  Height := 100;
end;

function TCsObj.IsLineObj: Boolean;
begin
  Result := False;
end;

function TCsObj.EndsFlip(out AFlipH, AFlipV: Boolean): Boolean;
begin
  AFlipH := False;
  AFlipV := False;
  Result := False;
end;

procedure TCsObj.SetEndsFlip(AFlipH, AFlipV: Boolean);
begin
end;

function TCsObj.GetEndLink(AEnd: Integer; out AName: string; out ASite: Integer): Boolean;
begin
  AName := '';
  ASite := 0;
  Result := False;
end;

procedure TCsObj.SetEndLink(AEnd: Integer; const AName: string; ASite: Integer);
begin
end;

function TCsObj.SiteCount(W, H: Double): Integer;
begin
  Result := 4;
end;

function TCsObj.SitePos(ASite: Integer; W, H: Double; out X, Y, Ang: Double): Boolean;
begin
  Result := ASite in [1..4];
  X := 0; Y := 0; Ang := 0;
  case ASite of
    1: begin X := W / 2; Y := 0; Ang := 270; end;
    2: begin X := 0; Y := H / 2; Ang := 180; end;
    3: begin X := W / 2; Y := H; Ang := 90; end;
    4: begin X := W; Y := H / 2; Ang := 0; end;
  end;
end;

function TCsObj.ConnPolyline(W, H: Double; out APts: TCsPointFs): Boolean;
begin
  APts := nil;
  Result := False;
end;

procedure TCsObj.SetConnVert(AVert: Boolean);
begin
end;

function TCsObj.XlsxIdCount: Integer;
begin
  Result := 1;
end;

function TCsObj.IsGroup: Boolean;
begin
  Result := False;
end;

function TCsObj.UngroupChildren(out AChildren: TCsObjs): Boolean;
begin
  AChildren := nil;
  Result := False;
end;

function TCsObj.CanRotate: Boolean;
begin
  Result := False;
end;

function TCsObj.RotDeg: Double;
begin
  Result := 0;
end;

procedure TCsObj.SetRotDeg(AValue: Double);
begin
end;

procedure TCsObj.FormToFrame(AX, AY, W, H: Double; out OX, OY: Double);
begin
  OX := AX;
  OY := AY;
end;

function TCsObj.HitFrame(AX, AY, W, H: Double): Boolean;
begin
  Result := (AX >= 0) and (AX <= W) and (AY >= 0) and (AY <= H);
end;

procedure TCsObj.RotHandleFrame(W, H: Double; out OX, OY: Double);
begin
  OX := W / 2;
  OY := -20;
end;

function TCsObj.RotFromFrame(AX, AY, W, H: Double; ASnap: Boolean): Double;
begin
  Result := 0;
end;

function TCsObj.AdjHandleCount(W, H: Double): Integer;
begin
  Result := 0;
end;

function TCsObj.AdjHandleFrame(I: Integer; W, H: Double; out OX, OY: Double): Boolean;
begin
  OX := 0;
  OY := 0;
  Result := False;
end;

function TCsObj.SetAdjHandle(I: Integer; AX, AY, W, H: Double): Boolean;
begin
  Result := False;
end;

function TCsObj.Clone: TCsObj;
begin
  Result := CsObjFromJsonText(ToJsonText);
end;

procedure TCsObj.SaveJson(AObj: TJSONObject);
begin
  AObj.Add('kind', Kind);
  if Name <> '' then AObj.Add('name', Name);
  AObj.Add('col', Col);
  AObj.Add('row', Row);
  AObj.Add('dx', DX);
  AObj.Add('dy', DY);
  AObj.Add('w', Width);
  AObj.Add('h', Height);
  DoSave(AObj);
end;

procedure TCsObj.LoadJson(AObj: TJSONObject);
begin
  Kind := AObj.Get('kind', Kind);
  Name := AObj.Get('name', '');
  Col := Max(0, AObj.Get('col', 0));
  Row := Max(0, AObj.Get('row', 0));
  DX := Max(0, AObj.Get('dx', 0));
  DY := Max(0, AObj.Get('dy', 0));
  Width := Max(1, AObj.Get('w', Width));
  Height := Max(1, AObj.Get('h', Height));
  DoLoad(AObj);
end;

function TCsObj.ToJsonText: string;
var
  O: TJSONObject;
begin
  O := TJSONObject.Create;
  try
    SaveJson(O);
    Result := O.AsJSON;
  finally
    O.Free;
  end;
end;

procedure TCsObj.DoSave(AObj: TJSONObject);
begin
end;

procedure TCsObj.DoLoad(AObj: TJSONObject);
begin
end;

procedure TCsObj.Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook);
begin
end;

function TCsObj.AdjustRefs(const AEdit: TCsfEdit; const AHome: string): Boolean;
begin
  Result := False;
end;

function TCsObj.AcceptsFormat: Boolean;
begin
  Result := False;
end;

function TCsObj.FormatStyle: TCsStyle;
begin
  Result := CsDefaultStyle;
end;

function TCsObj.ApplyFormat(const APatch: TCsStylePatch): Boolean;
begin
  Result := False;
end;

{ ---------- TCsObjRaw（登録されていない種類） ---------- }

procedure TCsObjRaw.DoSave(AObj: TJSONObject);
var
  D: TJSONData;
  O: TJSONObject;
  I: Integer;
  K: string;
begin
  { 読んだ JSON の、位置と名前と種類のほかを、そのまま書き戻す（位置は動かされているかもしれない） }
  if Json = '' then Exit;
  D := GetJSON(Json);
  try
    if not (D is TJSONObject) then Exit;
    O := TJSONObject(D);
    for I := 0 to O.Count - 1 do
    begin
      K := O.Names[I];
      if (K = 'kind') or (K = 'name') or (K = 'col') or (K = 'row') or (K = 'dx') or (K = 'dy') or (K = 'w') or (K = 'h') then Continue;
      AObj.Add(K, O.Items[I].Clone);
    end;
  finally
    D.Free;
  end;
end;

procedure TCsObjRaw.DoLoad(AObj: TJSONObject);
begin
  Json := AObj.AsJSON;
end;

procedure TCsObjRaw.Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook);
var
  F: TCsFontSpec;
  S: string;
begin
  P.FillRect(R, $00F0F0F0);
  P.Polygon([CsPointF(R.Left, R.Top), CsPointF(R.Right, R.Top), CsPointF(R.Right, R.Bottom), CsPointF(R.Left, R.Bottom)],
    CsPen($00A0A0A0, 0.75, pdDash), TGraphicsColor($1FFFFFFF));
  F := CsFontSpec('', 9, $00606060);
  S := rsThePartToShowThisObject;
  P.PushClip(R);
  try
    P.Text(R.Left + 4, R.Top + 4 + P.TextAscent(F), S, F);
    P.Text(R.Left + 4, R.Top + 6 + P.TextAscent(F) * 2 + P.TextDescent(F), '(' + Kind + ')', F);
  finally
    P.PopClip;
  end;
end;

{ ---------- シートの浮かぶ物 ---------- }

function TCsSheetData.ObjCount: Integer;
begin
  Result := Length(Objs);
end;

procedure CsClampObj(AData: TCsSheetData; AObj: TCsObj);
begin
  AObj.Col := EnsureRange(AObj.Col, 0, AData.ColCount - 1);
  AObj.Row := EnsureRange(AObj.Row, 0, AData.RowCount - 1);
  AObj.DX := Max(0, AObj.DX);
  AObj.DY := Max(0, AObj.DY);
  AObj.Width := Max(1, AObj.Width);
  AObj.Height := Max(1, AObj.Height);
end;

function TCsSheetData.AddObj(AObj: TCsObj): Integer;
begin
  CsClampObj(Self, AObj);
  BeginOp;
  try
    RecordObjs(Self);
    Result := Length(Objs);
    SetLength(Objs, Result + 1);
    Objs[Result] := AObj;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.ReplaceObjs(const ARemove: array of Integer; const AAdd: array of TCsObj; AAt: Integer);
var
  Del: array of Boolean;
  NewObjs: TCsObjs;
  I, N, K: Integer;
begin
  SetLength(Del, Length(Objs));
  for I := 0 to High(ARemove) do
    if (ARemove[I] >= 0) and (ARemove[I] <= High(Objs)) then Del[ARemove[I]] := True;
  for I := 0 to High(AAdd) do CsClampObj(Self, AAdd[I]);
  BeginOp;
  try
    RecordObjs(Self);
    RecordImages;
    { 画像の Layer：消した物を数えない。入れる位置より上なら、入れる数だけ足す }
    for I := 0 to High(Images) do
    begin
      N := 0;
      for K := 0 to Min(Images[I].Layer, Length(Objs)) - 1 do
        if not Del[K] then Inc(N);
      if N > AAt then Inc(N, Length(AAdd));
      Images[I].Layer := N;
    end;
    NewObjs := nil;
    for I := 0 to High(Objs) do
      if Del[I] then Objs[I].Free
      else begin SetLength(NewObjs, Length(NewObjs) + 1); NewObjs[High(NewObjs)] := Objs[I]; end;
    AAt := EnsureRange(AAt, 0, Length(NewObjs));
    N := Length(NewObjs);
    SetLength(NewObjs, N + Length(AAdd));
    for I := N - 1 downto AAt do NewObjs[I + Length(AAdd)] := NewObjs[I];
    for I := 0 to High(AAdd) do NewObjs[AAt + I] := AAdd[I];
    Objs := NewObjs;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.SetObj(AIndex: Integer; AObj: TCsObj);
begin
  if (AIndex < 0) or (AIndex > High(Objs)) then begin AObj.Free; Exit; end;
  if AObj = Objs[AIndex] then Exit;
  CsClampObj(Self, AObj);
  if AObj.ToJsonText = Objs[AIndex].ToJsonText then begin AObj.Free; Exit; end;
  BeginOp;
  try
    RecordObjs(Self);
    Objs[AIndex].Free;
    Objs[AIndex] := AObj;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.DeleteObj(AIndex: Integer);
var
  I: Integer;
begin
  if (AIndex < 0) or (AIndex > High(Objs)) then Exit;
  BeginOp;
  try
    RecordObjs(Self);
    RecordImages;
    for I := 0 to High(Images) do
      if Images[I].Layer > AIndex then Dec(Images[I].Layer);       // 物が 1 つ減るので、画像との上下は、そのまま
    Objs[AIndex].Free;
    for I := AIndex to High(Objs) - 1 do Objs[I] := Objs[I + 1];
    SetLength(Objs, Length(Objs) - 1);
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.MoveZ(AIsImage: Boolean; AIndex, AOp: Integer);
type
  TZItem = record
    IsImg: Boolean;
    Idx: Integer;
  end;
var
  L: array of TZItem;
  T: TZItem;
  I, K, P, Q, NObj, Seen: Integer;
  NewImgs: TCsImages;
  NewObjs: TCsObjs;
begin
  NObj := Length(Objs);
  if AIsImage then begin if (AIndex < 0) or (AIndex > High(Images)) then Exit; end
  else if (AIndex < 0) or (AIndex > NObj - 1) then Exit;
  { 今の重なりの順（下から）：Layer が K の画像は、物 K の前（K 番目の物より下） }
  SetLength(L, 0);
  for K := 0 to NObj do
  begin
    for I := 0 to High(Images) do
      if Min(Images[I].Layer, NObj) = K then
      begin
        SetLength(L, Length(L) + 1);
        L[High(L)].IsImg := True; L[High(L)].Idx := I;
      end;
    if K < NObj then
    begin
      SetLength(L, Length(L) + 1);
      L[High(L)].IsImg := False; L[High(L)].Idx := K;
    end;
  end;
  { 画像は、Layer の順・同じなら番号の順に並べた L の順が、画像の並びの順。L の中の、動かす物の位置 }
  P := -1;
  for K := 0 to High(L) do
    if (L[K].IsImg = AIsImage) and (L[K].Idx = AIndex) then P := K;
  if P < 0 then Exit;
  case AOp of
    0: Q := 0;
    1: Q := Max(0, P - 1);
    2: Q := Min(High(L), P + 1);
  else
    Q := High(L);
  end;
  if Q = P then Exit;
  T := L[P];
  if Q > P then for K := P to Q - 1 do L[K] := L[K + 1]
  else for K := P downto Q + 1 do L[K] := L[K - 1];
  L[Q] := T;
  BeginOp;
  try
    RecordObjs(Self);
    RecordImages;
    NewImgs := nil;
    NewObjs := nil;
    Seen := 0;
    for K := 0 to High(L) do
      if L[K].IsImg then
      begin
        SetLength(NewImgs, Length(NewImgs) + 1);
        NewImgs[High(NewImgs)] := Images[L[K].Idx];
        NewImgs[High(NewImgs)].Layer := Seen;
      end
      else
      begin
        SetLength(NewObjs, Length(NewObjs) + 1);
        NewObjs[High(NewObjs)] := Objs[L[K].Idx];
        Inc(Seen);
      end;
    Images := NewImgs;
    Objs := NewObjs;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.MoveObj(AFrom, ATo: Integer);
var
  O: TCsObj;
  I: Integer;
begin
  if (AFrom < 0) or (AFrom > High(Objs)) then Exit;
  ATo := EnsureRange(ATo, 0, High(Objs));
  if ATo = AFrom then Exit;
  BeginOp;
  try
    RecordObjs(Self);
    O := Objs[AFrom];
    if ATo > AFrom then
      for I := AFrom to ATo - 1 do Objs[I] := Objs[I + 1]
    else
      for I := AFrom downto ATo + 1 do Objs[I] := Objs[I - 1];
    Objs[ATo] := O;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.ClearObjs;
var
  I: Integer;
begin
  for I := 0 to High(Objs) do Objs[I].Free;
  Objs := nil;
end;

procedure TCsSheetData.SetObjs(const AObjs: TCsObjs);
var
  I: Integer;
begin
  ClearObjs;
  Objs := System.Copy(AObjs);
  for I := 0 to High(Objs) do CsClampObj(Self, Objs[I]);
  Changed(dcStyle, CsAllRange);
end;

function TCsSheetData.ObjsToStrings: TStringArray;
var
  I: Integer;
begin
  Result := nil;
  SetLength(Result, Length(Objs));
  for I := 0 to High(Objs) do Result[I] := Objs[I].ToJsonText;
end;

procedure TCsSheetData.ObjsFromStrings(const A: TStringArray);
var
  I: Integer;
  N: TCsObjs;
begin
  N := nil;
  SetLength(N, Length(A));
  for I := 0 to High(A) do N[I] := CsObjFromJsonText(A[I]);
  ClearObjs;
  Objs := N;
end;

{ 記録中なら、ASheet の物の今を、記録（このシートの CurRec）に覚える。同じシートは 1 回だけ（いちばん前の状態） }
procedure TCsSheetData.RecordObjs(ASheet: TCsSheetData);
var
  I: Integer;
begin
  if CurRec = nil then Exit;
  for I := 0 to High(CurRec.ObjEnts) do
    if CurRec.ObjEnts[I].Sheet = ASheet then Exit;
  I := Length(CurRec.ObjEnts);
  SetLength(CurRec.ObjEnts, I + 1);
  CurRec.ObjEnts[I].Sheet := ASheet;
  CurRec.ObjEnts[I].B := ASheet.ObjsToStrings;
  CurRec.ObjEnts[I].A := nil;
end;

function CsSameStrings(const A, B: TStringArray): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  if not Result then Exit;
  for I := 0 to High(A) do
    if A[I] <> B[I] then Exit(False);
end;

{ 記録の終わり：後の状態を覚え、変わらなかったシートは落とす }
procedure TCsSheetData.FinishObjs(R: TCsUndoRec);
var
  I, N: Integer;
begin
  N := 0;
  for I := 0 to High(R.ObjEnts) do
  begin
    R.ObjEnts[I].A := TCsSheetData(R.ObjEnts[I].Sheet).ObjsToStrings;
    if CsSameStrings(R.ObjEnts[I].B, R.ObjEnts[I].A) then Continue;
    R.ObjEnts[N] := R.ObjEnts[I];
    Inc(N);
  end;
  SetLength(R.ObjEnts, N);
end;

procedure TCsSheetData.ApplyObjs(ARec: TCsUndoRec; AUndo: Boolean);
var
  I: Integer;
  S: TCsSheetData;
begin
  for I := 0 to High(ARec.ObjEnts) do
  begin
    S := TCsSheetData(ARec.ObjEnts[I].Sheet);
    if (S <> Self) and ((Book = nil) or not Book.HasSheet(S)) then Continue;    // 消えたシート
    if AUndo then S.ObjsFromStrings(ARec.ObjEnts[I].B) else S.ObjsFromStrings(ARec.ObjEnts[I].A);
    S.Changed(dcStyle, CsAllRange);
    if S <> Self then S.MarkModified;
  end;
end;

{ 行・列の挿入・削除（ShiftCells から。行・列の全体のときだけ）：アンカーを一緒に動かす。画像（ShiftImages）と同じ決め }
procedure TCsSheetData.ShiftObjs(AVert, AInsert: Boolean; AL, AN, ACnt: Integer);
var
  I, A: Integer;
begin
  if Length(Objs) = 0 then Exit;
  for I := 0 to High(Objs) do
  begin
    if AVert then A := Objs[I].Row else A := Objs[I].Col;
    if A < AL then Continue;
    RecordObjs(Self);
    if AInsert then A := Min(A + AN, ACnt - 1)
    else if A >= AL + AN then A := A - AN
    else
    begin
      A := Min(AL, ACnt - 1);
      if AVert then Objs[I].DY := 0 else Objs[I].DX := 0;
    end;
    if AVert then Objs[I].Row := A else Objs[I].Col := A;
  end;
end;

{ ブックの全シートの物の、範囲の参照を直す（AdjustNameDefs から。行・列の挿入と削除・ずらし・移動・シート名の変更・シートの削除） }
procedure TCsSheetData.AdjustObjRefs(D: TCsWorkbook; const E: TCsfEdit);
var
  I, J: Integer;
  S: TCsSheetData;
  B: TStringArray;
  Ch: Boolean;
begin
  if D = nil then Exit;
  for I := 0 to D.SheetCount - 1 do
  begin
    S := D.SheetAt(I);
    if (S = nil) or (Length(S.Objs) = 0) then Continue;
    B := S.ObjsToStrings;
    Ch := False;
    for J := 0 to High(S.Objs) do
      if S.Objs[J].AdjustRefs(E, S.Name) then Ch := True;
    if not Ch then Continue;
    { 前の状態を覚える（このシートの記録。まだ覚えていなければ） }
    if CurRec <> nil then
    begin
      J := 0;
      while (J <= High(CurRec.ObjEnts)) and (CurRec.ObjEnts[J].Sheet <> S) do Inc(J);
      if J > High(CurRec.ObjEnts) then
      begin
        SetLength(CurRec.ObjEnts, J + 1);
        CurRec.ObjEnts[J].Sheet := S;
        CurRec.ObjEnts[J].B := B;
      end;
    end;
    if S <> Self then S.MarkModified;
    S.Changed(dcStyle, CsAllRange);
  end;
end;

{ ---------- 印刷の設定 ---------- }

const
  CsPaperNames: array[TCsPaperSize] of string = ('A4', 'A3', 'A5', 'B4', 'B5', 'Letter', 'Legal');
  CsPaperW: array[TCsPaperSize] of Double = (210, 297, 148, 257, 182, 215.9, 215.9);
  CsPaperH: array[TCsPaperSize] of Double = (297, 420, 210, 364, 257, 279.4, 355.6);

function CsPaperName(APaper: TCsPaperSize): string;
begin
  Result := CsPaperNames[APaper];
end;

function CsPaperFromName(const S: string; out APaper: TCsPaperSize): Boolean;
var
  P: TCsPaperSize;
begin
  for P := Low(TCsPaperSize) to High(TCsPaperSize) do
    if SameText(CsPaperNames[P], S) then begin APaper := P; Exit(True); end;
  APaper := psA4;
  Result := False;
end;

procedure CsPaperSizeMM(APaper: TCsPaperSize; out AWidth, AHeight: Double);
begin
  AWidth := CsPaperW[APaper];
  AHeight := CsPaperH[APaper];
end;

{ 既定：A4・縦・Excel の「標準」の余白（左右 0.7 インチ・上下 0.75 インチ・ヘッダーとフッター 0.3 インチ）・100 % }
function CsDefaultPageSetup: TCsPageSetup;
begin
  Result := Default(TCsPageSetup);
  Result.Paper := psA4;
  Result.MarginLeft := 1.778;
  Result.MarginRight := 1.778;
  Result.MarginTop := 1.905;
  Result.MarginBottom := 1.905;
  Result.MarginHeader := 0.762;
  Result.MarginFooter := 0.762;
  Result.Scale := 100;
end;

function CsSameInts(const A, B: array of Integer): Boolean;
var
  I: Integer;
begin
  Result := Length(A) = Length(B);
  if not Result then Exit;
  for I := 0 to High(A) do
    if A[I] <> B[I] then Exit(False);
end;

function CsSamePageSetup(const A, B: TCsPageSetup): Boolean;
begin
  Result := (A.Paper = B.Paper) and (A.Landscape = B.Landscape) and SameValue(A.MarginLeft, B.MarginLeft, 1E-6) and
    SameValue(A.MarginRight, B.MarginRight, 1E-6) and SameValue(A.MarginTop, B.MarginTop, 1E-6) and
    SameValue(A.MarginBottom, B.MarginBottom, 1E-6) and SameValue(A.MarginHeader, B.MarginHeader, 1E-6) and
    SameValue(A.MarginFooter, B.MarginFooter, 1E-6) and (A.Scale = B.Scale) and (A.FitWide = B.FitWide) and
    (A.FitTall = B.FitTall) and (A.CenterH = B.CenterH) and (A.CenterV = B.CenterV) and (A.HeaderLeft = B.HeaderLeft) and
    (A.HeaderCenter = B.HeaderCenter) and (A.HeaderRight = B.HeaderRight) and (A.FooterLeft = B.FooterLeft) and
    (A.FooterCenter = B.FooterCenter) and (A.FooterRight = B.FooterRight) and CsSameInts(A.RowBreaks, B.RowBreaks) and
    CsSameInts(A.ColBreaks, B.ColBreaks) and (A.PrintGrid = B.PrintGrid) and (A.PrintHeadings = B.PrintHeadings) and
    (A.OverThenDown = B.OverThenDown);
end;

function CsIsDefaultPageSetup(const A: TCsPageSetup): Boolean;
begin
  Result := CsSamePageSetup(A, CsDefaultPageSetup);
end;

function CsPageSetupToJson(const A: TCsPageSetup): TJSONObject;

  function Ints(const V: array of Integer): TJSONArray;
  var
    I: Integer;
  begin
    Result := TJSONArray.Create;
    for I := 0 to High(V) do Result.Add(V[I]);
  end;

  procedure Str(const AName, AValue: string);
  begin
    if AValue <> '' then Result.Add(AName, AValue);
  end;

begin
  Result := TJSONObject.Create;
  Result.Add('paper', CsPaperName(A.Paper));
  if A.Landscape then Result.Add('landscape', True);
  Result.Add('margins', TJSONArray.Create([A.MarginLeft, A.MarginRight, A.MarginTop, A.MarginBottom, A.MarginHeader, A.MarginFooter]));
  Result.Add('scale', A.Scale);
  if (A.FitWide > 0) or (A.FitTall > 0) then
  begin
    Result.Add('fitWide', A.FitWide);
    Result.Add('fitTall', A.FitTall);
  end;
  if A.CenterH then Result.Add('centerH', True);
  if A.CenterV then Result.Add('centerV', True);
  Str('headerL', A.HeaderLeft);
  Str('headerC', A.HeaderCenter);
  Str('headerR', A.HeaderRight);
  Str('footerL', A.FooterLeft);
  Str('footerC', A.FooterCenter);
  Str('footerR', A.FooterRight);
  if Length(A.RowBreaks) > 0 then Result.Add('rowBreaks', Ints(A.RowBreaks));
  if Length(A.ColBreaks) > 0 then Result.Add('colBreaks', Ints(A.ColBreaks));
  if A.PrintGrid then Result.Add('printGrid', True);
  if A.PrintHeadings then Result.Add('printHeadings', True);
  if A.OverThenDown then Result.Add('overThenDown', True);
end;

function CsPageSetupFromJson(AObj: TJSONObject): TCsPageSetup;
var
  D: TJSONData;
  Ar: TJSONArray;

  function Ints(const AName: string): TIntegerDynArray;
  var
    X: TJSONData;
    I: Integer;
  begin
    Result := nil;
    X := AObj.Find(AName);
    if not (X is TJSONArray) then Exit;
    SetLength(Result, TJSONArray(X).Count);
    for I := 0 to TJSONArray(X).Count - 1 do Result[I] := Max(0, TJSONArray(X).Integers[I]);
  end;

  function M(AIndex: Integer; ADef: Double): Double;
  begin
    if (Ar <> nil) and (AIndex < Ar.Count) and (Ar[AIndex].JSONType = jtNumber) then Result := Max(0, Ar[AIndex].AsFloat)
    else Result := ADef;
  end;

begin
  Result := CsDefaultPageSetup;
  CsPaperFromName(AObj.Get('paper', 'A4'), Result.Paper);
  Result.Landscape := AObj.Get('landscape', False);
  Ar := nil;
  D := AObj.Find('margins');
  if D is TJSONArray then Ar := TJSONArray(D);
  Result.MarginLeft := M(0, Result.MarginLeft);
  Result.MarginRight := M(1, Result.MarginRight);
  Result.MarginTop := M(2, Result.MarginTop);
  Result.MarginBottom := M(3, Result.MarginBottom);
  Result.MarginHeader := M(4, Result.MarginHeader);
  Result.MarginFooter := M(5, Result.MarginFooter);
  Result.Scale := EnsureRange(AObj.Get('scale', 100), 10, 400);
  Result.FitWide := Max(0, AObj.Get('fitWide', 0));
  Result.FitTall := Max(0, AObj.Get('fitTall', 0));
  Result.CenterH := AObj.Get('centerH', False);
  Result.CenterV := AObj.Get('centerV', False);
  Result.HeaderLeft := AObj.Get('headerL', '');
  Result.HeaderCenter := AObj.Get('headerC', '');
  Result.HeaderRight := AObj.Get('headerR', '');
  Result.FooterLeft := AObj.Get('footerL', '');
  Result.FooterCenter := AObj.Get('footerC', '');
  Result.FooterRight := AObj.Get('footerR', '');
  Result.RowBreaks := Ints('rowBreaks');
  Result.ColBreaks := Ints('colBreaks');
  Result.PrintGrid := AObj.Get('printGrid', False);
  Result.PrintHeadings := AObj.Get('printHeadings', False);
  Result.OverThenDown := AObj.Get('overThenDown', False);
end;

procedure TCsSheetData.RecordPage;
begin
  if (CurRec = nil) or CurRec.HasPage then Exit;
  CurRec.HasPage := True;
  CurRec.PB := PageSetup;
  CurRec.PB.RowBreaks := System.Copy(PageSetup.RowBreaks);
  CurRec.PB.ColBreaks := System.Copy(PageSetup.ColBreaks);
end;

procedure TCsSheetData.FinishPage(R: TCsUndoRec);
begin
  R.PA := PageSetup;
  R.PA.RowBreaks := System.Copy(PageSetup.RowBreaks);
  R.PA.ColBreaks := System.Copy(PageSetup.ColBreaks);
  if CsSamePageSetup(R.PB, R.PA) then R.HasPage := False;
end;

procedure TCsSheetData.ApplyPage(ARec: TCsUndoRec; AUndo: Boolean);
begin
  if not ARec.HasPage then Exit;
  if AUndo then PageSetup := ARec.PB else PageSetup := ARec.PA;
  PageSetup.RowBreaks := System.Copy(PageSetup.RowBreaks);
  PageSetup.ColBreaks := System.Copy(PageSetup.ColBreaks);
  Changed(dcStyle, CsAllRange);
end;

procedure TCsSheetData.SetPageSetup(const AValue: TCsPageSetup);
var
  V: TCsPageSetup;
begin
  if CsSamePageSetup(AValue, PageSetup) then Exit;
  V := AValue;
  V.Scale := EnsureRange(V.Scale, 10, 400);
  V.FitWide := Max(0, V.FitWide);
  V.FitTall := Max(0, V.FitTall);
  V.RowBreaks := System.Copy(AValue.RowBreaks);
  V.ColBreaks := System.Copy(AValue.ColBreaks);
  BeginOp;
  try
    RecordPage;
    PageSetup := V;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

{ 行・列の挿入・削除で、改ページの位置を動かす（消した行・列の改ページは消す） }
procedure TCsSheetData.ShiftBreaks(AVert, AInsert: Boolean; AL, AN: Integer);
var
  Src, Dst: TIntegerDynArray;
  I, V, N: Integer;
begin
  if AVert then Src := PageSetup.RowBreaks else Src := PageSetup.ColBreaks;
  if Length(Src) = 0 then Exit;
  Dst := nil;
  SetLength(Dst, Length(Src));
  N := 0;
  for I := 0 to High(Src) do
  begin
    V := Src[I];
    if V >= AL then
    begin
      if AInsert then Inc(V, AN)
      else if V < AL + AN then Continue
      else Dec(V, AN);
    end;
    if (N > 0) and (Dst[N - 1] = V) then Continue;
    Dst[N] := V;
    Inc(N);
  end;
  SetLength(Dst, N);
  if CsSameInts(Src, Dst) then Exit;
  RecordPage;
  if AVert then PageSetup.RowBreaks := Dst else PageSetup.ColBreaks := Dst;
end;

{ 印刷範囲・見出しの繰り返し：Excel と同じく、そのシートだけの名前で持つ }
function CsSheetNameText(AData: TCsSheetData; const AName: string): string;
var
  B: TCsWorkbook;
begin
  Result := '';
  B := AData.GetBook(False);
  if (B = nil) or (AData.SheetId < 0) then Exit;
  Result := B.Engine.NameText(AName, AData.SheetId);
  if (Result <> '') and (Result[1] = '=') then Delete(Result, 1, 1);
end;

{ 印刷範囲・見出しの繰り返しの文字を、Excel の形（シート名つき・絶対の番地）にそろえる。
  'A1:C5' → 'Sheet1!$A$1:$C$5'、'1:2' → 'Sheet1!$1:$2'。カンマで区切った複数も。読めない所は、そのまま }
function CsPrintRefText(const ASheet, ARef: string): string;

  function AbsCell(const S: string): string;
  var
    I: Integer;
    L, D: string;
  begin
    L := '';
    D := '';
    for I := 1 to Length(S) do
      if S[I] = '$' then Continue
      else if S[I] in ['A'..'Z', 'a'..'z'] then
      begin
        if D <> '' then Exit(S);
        L := L + UpCase(S[I]);
      end
      else if S[I] in ['0'..'9'] then D := D + S[I]
      else Exit(S);
    Result := '';
    if L <> '' then Result := '$' + L;
    if D <> '' then Result := Result + '$' + D;
    if Result = '' then Result := S;
  end;

  function SheetPrefix: string;
  var
    I: Integer;
    Q: Boolean;
  begin
    if ASheet = '' then Exit('');               // 名前のないシート（ブックに入らない TCsheet）は、番地だけ
    Q := False;
    for I := 1 to Length(ASheet) do
      if not (ASheet[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then Q := True;
    if (ASheet <> '') and (ASheet[1] in ['0'..'9']) then Q := True;
    if Q then Result := '''' + StringReplace(ASheet, '''', '''''', [rfReplaceAll]) + '''!'
    else Result := ASheet + '!';
  end;

var
  Parts: TStringArray;
  I, K: Integer;
  P, Sh, Rg: string;
begin
  Result := '';
  Parts := ARef.Split([',']);
  for I := 0 to High(Parts) do
  begin
    P := Trim(Parts[I]);
    if P = '' then Continue;
    K := P.LastIndexOf('!');
    if K >= 0 then
    begin
      Sh := Copy(P, 1, K + 1);
      Rg := Copy(P, K + 2, MaxInt);
    end
    else
    begin
      Sh := SheetPrefix;
      Rg := P;
    end;
    K := Pos(':', Rg);
    if K > 0 then Rg := AbsCell(Copy(Rg, 1, K - 1)) + ':' + AbsCell(Copy(Rg, K + 1, MaxInt))
    else Rg := AbsCell(Rg);
    if Result <> '' then Result := Result + ',';
    Result := Result + Sh + Rg;
  end;
end;

procedure CsSetSheetNameText(AData: TCsSheetData; const AName, ARef: string);
var
  B: TCsWorkbook;
  R: string;
begin
  B := AData.GetBook(True);
  if (B = nil) or (AData.SheetId < 0) then Exit;
  R := Trim(ARef);
  if (R <> '') and (R[1] = '=') then Delete(R, 1, 1);
  R := CsPrintRefText(AData.Name, R);
  if R = '' then B.Engine.DeleteName(AName, AData.SheetId)
  else B.Engine.LoadName(AName, '=' + R, AData.SheetId, False);
  AData.MarkModified;
  AData.Changed(dcNames, CsAllRange);
end;

function TCsSheetData.PrintArea: string;
begin
  Result := CsSheetNameText(Self, '_xlnm.Print_Area');
end;

procedure TCsSheetData.SetPrintArea(const ARef: string);
begin
  CsSetSheetNameText(Self, '_xlnm.Print_Area', ARef);
end;

function TCsSheetData.PrintTitles: string;
begin
  Result := CsSheetNameText(Self, '_xlnm.Print_Titles');
end;

procedure TCsSheetData.SetPrintTitles(const ARef: string);
begin
  CsSetSheetNameText(Self, '_xlnm.Print_Titles', ARef);
end;
