{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsheet.pas の一部（実装部を、分けたもの。uCsheet.pas から {$I} で取り込む。単独ではコンパイルしない）。
  段階 F9：画像（セルに固定した絵）。中身・元に戻すは、データ層（uCsData_image.inc）。ここは、描くことと API }

function TCsheet.ImageCount: Integer;
begin
  Result := FData.ImageCount;
end;

function TCsheet.Image(AIndex: Integer): TCsImage;
begin
  if (AIndex < 0) or (AIndex >= FData.ImageCount) then
    raise ECsRef.CreateFmt(rsPictureIndexDIsOutOf, [AIndex]);
  Result := FData.Images[AIndex];
end;

function TCsheet.AddImage(const AImg: TCsImage): Integer;
begin
  CheckCell(AImg.Col, AImg.Row);
  Result := FData.AddImage(AImg);
  SetModified(True);
end;

function TCsheet.AddImageFile(const AFileName: string; ACol, ARow: Integer): Integer;
begin
  CheckCell(ACol, ARow);
  Result := AddImage(CsLoadImageFile(AFileName, ACol, ARow));     // 形式が分からなければ ECsFormat
end;

procedure TCsheet.SetImage(AIndex: Integer; const AImg: TCsImage);
begin
  Image(AIndex);
  CheckCell(AImg.Col, AImg.Row);
  FData.SetImage(AIndex, AImg);
  SetModified(True);
end;

procedure TCsheet.DeleteImage(AIndex: Integer);
begin
  Image(AIndex);
  FData.DeleteImage(AIndex);
  SetModified(True);
end;

{ 画像の、画面の上の位置。ARefC・ARefR（LCL の番号）の左上 ARef から数える。見えないと分かれば False }
function TCsheet.ImgRectFrom(AIndex, ARefC, ARefR: Integer; const ARef: TPoint; out ARect: TRect): Boolean;
var
  X, Y, K, C, R, W, H: Integer;
begin
  Result := False;
  ARect := Rect(0, 0, 0, 0);
  if (AIndex < 0) or (AIndex >= FData.ImageCount) then Exit;
  with FData.Images[AIndex] do
  begin
    C := Col + 1;
    R := Row + 1;
    W := Px(Width);
    H := Px(Height);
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
        if X + Px(DX) + W < 0 then Exit;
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
        if Y + Px(DY) + H < 0 then Exit;
      end;
    ARect := Rect(X + Px(DX), Y + Px(DY), X + Px(DX) + W, Y + Px(DY) + H);
  end;
  Result := True;
end;

{ 画面の上の位置（固定していない部分から数える。見えなければ空） }
function TCsheet.ImageRect(AIndex: Integer): TRect;
var
  V: TRect;
  Rc: TRect;
begin
  Result := Rect(0, 0, 0, 0);
  if not HandleAllocated then Exit;
  V := GCache.VisibleGrid;
  Rc := CellRect(V.Left, V.Top);
  if not ImgRectFrom(AIndex, V.Left, V.Top, Rc.TopLeft, Result) then Result := Rect(0, 0, 0, 0);
end;

{ 点（画面）の下の画像（上のものから。なければ -1） }
function TCsheet.ImageAt(X, Y: Integer): Integer;
var
  I: Integer;
begin
  for I := FData.ImageCount - 1 downto 0 do
    if PtInRect(ImageRect(I), Point(X, Y)) then Exit(I);
  Result := -1;
end;

{ 画像の絵（読めなければ nil）。同じ中身は、覚えたものを使う }
function TCsheet.ImgPic(const AImg: TCsImage): TPicture;
var
  I: Integer;
  M: TMemoryStream;
  P: TPicture;
begin
  for I := 0 to High(FImgPics) do
    if (Pointer(FImgPics[I].Data) = Pointer(AImg.Data)) or (FImgPics[I].Data = AImg.Data) then Exit(FImgPics[I].Pic);
  P := TPicture.Create;
  M := TMemoryStream.Create;
  try
    if AImg.Data <> '' then M.WriteBuffer(AImg.Data[1], Length(AImg.Data));
    M.Position := 0;
    try
      P.LoadFromStreamWithFileExt(M, '.' + AImg.Ext);
    except
      FreeAndNil(P);
    end;
  finally
    M.Free;
  end;
  SetLength(FImgPics, Length(FImgPics) + 1);
  FImgPics[High(FImgPics)].Data := AImg.Data;
  FImgPics[High(FImgPics)].Pic := P;
  Result := P;
end;

procedure TCsheet.ImgCacheClear;
var
  I: Integer;
begin
  for I := 0 to High(FImgPics) do FImgPics[I].Pic.Free;
  FImgPics := nil;
end;

{ ---- 段階 F9 の残し：画像のマウス操作 ---- }

function TCsheet.GetSelImage: Integer;
begin
  if (FSelImage < 0) or (FSelImage >= FData.ImageCount) then Result := -1 else Result := FSelImage;
end;

procedure TCsheet.SetSelImage(AValue: Integer);
begin
  if (AValue < 0) or (AValue >= FData.ImageCount) then AValue := -1;
  if AValue = GetSelImage then begin FSelImage := AValue; Exit; end;
  FSelImage := AValue;
  Invalidate;
end;

{ マウスで選べるか（読み取り専用・保護のシートでは、選ばない） }
function TCsheet.ImgEditable: Boolean;
begin
  Result := not FReadOnly and not FData.SheetProtected and not (csDesigning in ComponentState) and (FData.ImageCount > 0);
end;

function TCsheet.ImageHandleAt(X, Y: Integer): Integer;
var
  R: TRect;
  I: Integer;
  P: TPoint;
begin
  Result := -1;
  if GetSelImage < 0 then Exit;
  R := ImageRect(FSelImage);
  if IsRectEmpty(R) then Exit;
  for I := 0 to 7 do
  begin
    P := CsImgHandlePt(R, I);
    if (Abs(X - P.X) <= 4) and (Abs(Y - P.Y) <= 4) then Exit(I);
  end;
end;

{ 引いている間の位置（画面）。取っ手は、反対の辺を止めて動かす。小さくても 4 点 }
function TCsheet.ImgDragRect(X, Y: Integer; AShift: TShiftState): TRect;
var
  DX, DY, M, W0, H0, W, H: Integer;
begin
  DX := X - FImgPt0.X;
  DY := Y - FImgPt0.Y;
  Result := FImgR0;
  if FImgHandle < 0 then
  begin
    OffsetRect(Result, DX, DY);
    Exit;
  end;
  M := Px(4);
  if FImgHandle in [0, 6, 7] then Result.Left := Min(Result.Left + DX, Result.Right - M);
  if FImgHandle in [2, 3, 4] then Result.Right := Max(Result.Right + DX, Result.Left + M);
  if FImgHandle in [0, 1, 2] then Result.Top := Min(Result.Top + DY, Result.Bottom - M);
  if FImgHandle in [4, 5, 6] then Result.Bottom := Max(Result.Bottom + DY, Result.Top + M);
  if (ssShift in AShift) and (FImgHandle in [0, 2, 4, 6]) then
  begin
    { 角：大きく変わった方に合わせて、縦横の比を保つ }
    W0 := Max(1, FImgR0.Right - FImgR0.Left);
    H0 := Max(1, FImgR0.Bottom - FImgR0.Top);
    W := Result.Right - Result.Left;
    H := Result.Bottom - Result.Top;
    if Int64(W) * H0 >= Int64(H) * W0 then H := Max(M, Round(W * H0 / W0)) else W := Max(M, Round(H * W0 / H0));
    if FImgHandle in [0, 6] then Result.Left := Result.Right - W else Result.Right := Result.Left + W;
    if FImgHandle in [0, 2] then Result.Top := Result.Bottom - H else Result.Bottom := Result.Top + H;
  end;
end;

{ 離した：画面の位置を、セル（左上）とずれ・大きさ（点）に直して、SetImage（1 回で元に戻せる） }
procedure TCsheet.ImgDrop(X, Y: Integer; AShift: TShiftState);
var
  I, C, R, V: Integer;
  Img, Old: TCsImage;
  NR: TRect;

  function Unpx(AValue: Integer): Integer;
  begin
    Result := Round(AValue * 100 / FZoom * 96 / Font.PixelsPerInch);
  end;

begin
  I := GetSelImage;
  if I < 0 then Exit;
  if (Abs(X - FImgPt0.X) < 3) and (Abs(Y - FImgPt0.Y) < 3) then Exit;     // 少しだけは、押しただけ
  NR := ImgDragRect(X, Y, AShift);
  Old := FData.Images[I];
  Img := Old;
  if FImgHandle >= 0 then
  begin
    Img.Width := Max(1, Unpx(NR.Right - NR.Left));
    Img.Height := Max(1, Unpx(NR.Bottom - NR.Top));
  end;
  { 左上：列 }
  C := Img.Col;
  V := Img.DX + Unpx(NR.Left - FImgR0.Left);
  while (V < 0) and (C > 0) do
  begin
    Dec(C);
    if not IsColHidden(C) then Inc(V, GetColW(C));
  end;
  if V < 0 then V := 0;
  while (C < SheetColCount - 1) and (IsColHidden(C) or (V >= GetColW(C))) do
  begin
    if not IsColHidden(C) then Dec(V, GetColW(C));
    Inc(C);
  end;
  Img.Col := C;
  Img.DX := V;
  { 左上：行 }
  R := Img.Row;
  V := Img.DY + Unpx(NR.Top - FImgR0.Top);
  while (V < 0) and (R > 0) do
  begin
    Dec(R);
    if not IsRowHidden(R) then Inc(V, GetRowH(R));
  end;
  if V < 0 then V := 0;
  while (R < SheetRowCount - 1) and (IsRowHidden(R) or (V >= GetRowH(R))) do
  begin
    if not IsRowHidden(R) then Dec(V, GetRowH(R));
    Inc(R);
  end;
  Img.Row := R;
  Img.DY := V;
  if (Img.Col = Old.Col) and (Img.Row = Old.Row) and (Img.DX = Old.DX) and (Img.DY = Old.DY) and
     (Img.Width = Old.Width) and (Img.Height = Old.Height) then Exit;
  SetImage(I, Img);
  Invalidate;
end;

{ クリップボードに、画像があるか（文字やセルの範囲が一緒にあるときは、そちらを優先するので、ここは画像だけ） }
function TCsheet.ClipboardHasImage: Boolean;
begin
  Result := False;
  try
    Result := Clipboard.HasPictureFormat and not Clipboard.HasFormat(CF_TEXT) and not Clipboard.HasFormat(CsClipFormat);
  except
  end;
end;

{ 選んでいる画像を、クリップボードに写す（ACut なら、消す） }
procedure TCsheet.CopyImage(ACut: Boolean);
var
  I: Integer;
  Pic: TPicture;
  M: TMemoryStream;
  Img: TCsImage;
begin
  I := GetSelImage;
  if I < 0 then Exit;
  Img := FData.Images[I];
  Pic := TPicture.Create;
  M := TMemoryStream.Create;
  try
    if Length(Img.Data) > 0 then M.WriteBuffer(Img.Data[1], Length(Img.Data));
    M.Position := 0;
    try
      Pic.LoadFromStreamWithFileExt(M, '.' + Img.Ext);
      Clipboard.Assign(Pic);
    except
      Exit;                      // 読めない画像は、写さない（消さない）
    end;
  finally
    M.Free;
    Pic.Free;
  end;
  if ACut and ImgEditable then
  begin
    DeleteImage(I);
    FSelImage := -1;
    Invalidate;
  end;
end;

{ クリップボードの画像を、PNG にして貼る。画像か物を選んでいれば、その位置から少しずらして、選んでいなければ、選んでいるセルへ }
function TCsheet.PasteImage: Boolean;
var
  Pic: TPicture;
  Png: TPortableNetworkGraphic;
  M: TMemoryStream;
  S: RawByteString;
  Img: TCsImage;
  C, R, X, Y: Integer;
begin
  Result := False;
  if FReadOnly or FData.SheetProtected or not ClipboardHasImage then Exit;
  S := '';
  Pic := TPicture.Create;
  Png := TPortableNetworkGraphic.Create;
  M := TMemoryStream.Create;
  try
    try
      Pic.LoadFromClipboardFormat(Clipboard.FindPictureFormatID);
      Png.Assign(Pic.Graphic);
      Png.SaveToStream(M);
    except
      Exit;
    end;
    SetLength(S, M.Size);
    M.Position := 0;
    if M.Size > 0 then M.ReadBuffer(S[1], M.Size);
  finally
    M.Free;
    Png.Free;
    Pic.Free;
  end;
  if S = '' then Exit;
  if GetSelImage >= 0 then
  begin
    C := FData.Images[GetSelImage].Col; R := FData.Images[GetSelImage].Row;
    X := FData.Images[GetSelImage].DX + 12; Y := FData.Images[GetSelImage].DY + 12;
  end
  else if GetSelObj >= 0 then
  begin
    C := FData.Objs[GetSelObj].Col; R := FData.Objs[GetSelObj].Row;
    X := FData.Objs[GetSelObj].DX + 12; Y := FData.Objs[GetSelObj].DY + 12;
  end
  else
  begin
    C := FActCol; R := FActRow; X := 0; Y := 0;
  end;
  NormalizeAnchor(C, R, X, Y);
  try
    Img := CsMakeImage(S, C, R);
  except
    Exit;
  end;
  Img.Name := '';
  Img.DX := X;
  Img.DY := Y;
  SetSelImage(AddImage(Img));
  Invalidate;
  Result := True;
end;

{ 画像を選んでいるときのキー。Delete・BackSpace で消す、Esc でやめる。ほかのキーは、選ぶのをやめて、ふつうに }
function TCsheet.ImgKey(var AKey: Word; AShift: TShiftState): Boolean;
begin
  Result := False;
  if GetSelImage < 0 then Exit;
  case AKey of
    VK_DELETE, VK_BACK:
      begin
        if ImgEditable then DeleteImage(FSelImage);
        FSelImage := -1;
        Invalidate;
        AKey := 0;
        Result := True;
      end;
    VK_ESCAPE:
      begin
        SetSelImage(-1);
        AKey := 0;
        Result := True;
      end;
    Ord('C'), Ord('X'):
      if ssCtrl in AShift then
      begin
        CopyImage(AKey = Ord('X'));
        AKey := 0;
        Result := True;
      end
      else SetSelImage(-1);
    Ord('V'):
      if ssCtrl in AShift then
      begin
        Paste(pmAll);
        AKey := 0;
        Result := True;
      end
      else SetSelImage(-1);
    VK_SHIFT, VK_CONTROL, VK_MENU: ;
  else
    SetSelImage(-1);
  end;
end;
