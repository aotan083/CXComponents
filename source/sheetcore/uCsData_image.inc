{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsData.pas の一部（実装部を、分けたもの。uCsData.pas から {$I} で取り込む。単独ではコンパイルしない）。
  段階 F9：画像（セルに固定した絵。TCsheet_TestSpec.md 36 章 IM） }

{ 画像の中身から、種類（png・jpeg・gif・bmp）と大きさ（点）を読む。読めなければ False }
function CsImageInfo(const AData: RawByteString; out AExt: string; out AWidth, AHeight: Integer): Boolean;

  function B(I: Integer): Integer; inline;      // 0 から数えたバイト
  begin
    if I < Length(AData) then Result := Ord(AData[I + 1]) else Result := 0;
  end;

var
  P, L, M: Integer;
begin
  Result := False;
  AExt := '';
  AWidth := 0;
  AHeight := 0;
  if Length(AData) < 10 then Exit;
  if (B(0) = $89) and (B(1) = $50) and (B(2) = $4E) and (B(3) = $47) then
  begin
    AExt := 'png';
    AWidth := (B(16) shl 24) or (B(17) shl 16) or (B(18) shl 8) or B(19);
    AHeight := (B(20) shl 24) or (B(21) shl 16) or (B(22) shl 8) or B(23);
  end
  else if (B(0) = Ord('G')) and (B(1) = Ord('I')) and (B(2) = Ord('F')) then
  begin
    AExt := 'gif';
    AWidth := B(6) or (B(7) shl 8);
    AHeight := B(8) or (B(9) shl 8);
  end
  else if (B(0) = Ord('B')) and (B(1) = Ord('M')) then
  begin
    AExt := 'bmp';
    AWidth := B(18) or (B(19) shl 8) or (B(20) shl 16) or (B(21) shl 24);
    AHeight := Abs(LongInt(B(22) or (B(23) shl 8) or (B(24) shl 16) or (B(25) shl 24)));
  end
  else if (B(0) = $FF) and (B(1) = $D8) then
  begin
    AExt := 'jpeg';
    { SOFn の印を探す（FFC0〜FFCF。C4・C8・CC は除く） }
    P := 2;
    while P + 9 < Length(AData) do
    begin
      if B(P) <> $FF then begin Inc(P); Continue; end;
      M := B(P + 1);
      if (M = $D8) or (M = $01) or ((M >= $D0) and (M <= $D7)) or (M = $FF) then begin Inc(P, 1 + Ord(M <> $FF)); Continue; end;
      L := (B(P + 2) shl 8) or B(P + 3);
      if (M >= $C0) and (M <= $CF) and not (M in [$C4, $C8, $CC]) then
      begin
        AHeight := (B(P + 5) shl 8) or B(P + 6);
        AWidth := (B(P + 7) shl 8) or B(P + 8);
        Break;
      end;
      Inc(P, 2 + L);
    end;
  end
  else Exit;
  Result := (AWidth > 0) and (AHeight > 0) and (AWidth < 100000) and (AHeight < 100000);
end;

function CsImageMime(const AExt: string): string;
begin
  if AExt = 'jpeg' then Result := 'image/jpeg'
  else if AExt = 'gif' then Result := 'image/gif'
  else if AExt = 'bmp' then Result := 'image/bmp'
  else Result := 'image/png';
end;

function CsMakeImage(const AData: RawByteString; ACol, ARow: Integer): TCsImage;
var
  W, H: Integer;
  E: string;
begin
  Result := Default(TCsImage);
  if not CsImageInfo(AData, E, W, H) then
    raise ECsFormat.Create(rsUnknownPictureFormatPngJpegGif);
  Result.Data := AData;
  Result.Ext := E;
  Result.Col := ACol;
  Result.Row := ARow;
  Result.Width := W;
  Result.Height := H;
end;

function CsLoadImageFile(const AFileName: string; ACol, ARow: Integer): TCsImage;
var
  F: TFileStream;
  S: RawByteString;
begin
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    S := '';
    SetLength(S, F.Size);
    if Length(S) > 0 then F.ReadBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
  Result := CsMakeImage(S, ACol, ARow);
  Result.Name := ChangeFileExt(ExtractFileName(AFileName), '');
end;

function CsSameImage(const A, B: TCsImage): Boolean;
begin
  Result := (A.Col = B.Col) and (A.Row = B.Row) and (A.DX = B.DX) and (A.DY = B.DY) and (A.Width = B.Width) and
    (A.Height = B.Height) and (A.Layer = B.Layer) and (A.Ext = B.Ext) and (A.Name = B.Name) and (A.Data = B.Data);
end;

function TCsSheetData.ImageCount: Integer;
begin
  Result := Length(Images);
end;

procedure TCsSheetData.RecordImages;
begin
  if (CurRec = nil) or CurRec.HasImg then Exit;
  CurRec.HasImg := True;
  CurRec.IB := System.Copy(Images);
end;

procedure TCsSheetData.FinishImages(R: TCsUndoRec);
var
  I: Integer;
begin
  R.IA := System.Copy(Images);
  if Length(R.IB) = Length(R.IA) then
  begin
    R.HasImg := False;
    for I := 0 to High(R.IA) do
      if not CsSameImage(R.IB[I], R.IA[I]) then R.HasImg := True;
  end;
  if not R.HasImg then begin R.IB := nil; R.IA := nil; end;
end;

procedure TCsSheetData.ApplyImages(ARec: TCsUndoRec; AUndo: Boolean);
begin
  if not ARec.HasImg then Exit;
  if AUndo then Images := System.Copy(ARec.IB) else Images := System.Copy(ARec.IA);
  Changed(dcStyle, CsAllRange);
end;

function TCsSheetData.AddImage(const AImg: TCsImage): Integer;
var
  X: TCsImage;
begin
  X := AImg;
  X.Col := EnsureRange(X.Col, 0, ColCount - 1);
  X.Row := EnsureRange(X.Row, 0, RowCount - 1);
  X.Width := Max(1, X.Width);
  X.Height := Max(1, X.Height);
  BeginOp;
  try
    RecordImages;
    Result := Length(Images);
    SetLength(Images, Result + 1);
    Images[Result] := X;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.SetImage(AIndex: Integer; const AImg: TCsImage);
var
  X: TCsImage;
begin
  if (AIndex < 0) or (AIndex > High(Images)) then Exit;
  X := AImg;
  X.Col := EnsureRange(X.Col, 0, ColCount - 1);
  X.Row := EnsureRange(X.Row, 0, RowCount - 1);
  X.Width := Max(1, X.Width);
  X.Height := Max(1, X.Height);
  if CsSameImage(X, Images[AIndex]) then Exit;
  BeginOp;
  try
    RecordImages;
    Images[AIndex] := X;
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.DeleteImage(AIndex: Integer);
var
  I: Integer;
begin
  if (AIndex < 0) or (AIndex > High(Images)) then Exit;
  BeginOp;
  try
    RecordImages;
    for I := AIndex to High(Images) - 1 do Images[I] := Images[I + 1];
    SetLength(Images, Length(Images) - 1);
    Changed(dcStyle, CsAllRange);
  finally
    EndOp;
  end;
end;

procedure TCsSheetData.SetImages(const AImages: TCsImages);
begin
  Images := System.Copy(AImages);
  Changed(dcStyle, CsAllRange);
end;

{ 行・列の挿入・削除（ShiftCells から。行・列の全体のときだけ）：固定したセルを、一緒に動かす。消した行・列にあれば、その位置へ }
procedure TCsSheetData.ShiftImages(AVert, AInsert: Boolean; AL, AN, ACnt: Integer);
var
  I, A: Integer;
  Ch: Boolean;
begin
  if Length(Images) = 0 then Exit;
  Ch := False;
  for I := 0 to High(Images) do
  begin
    if AVert then A := Images[I].Row else A := Images[I].Col;
    if A < AL then Continue;
    if not Ch then RecordImages;
    Ch := True;
    if AInsert then A := Min(A + AN, ACnt - 1)
    else if A >= AL + AN then A := A - AN
    else
    begin
      A := Min(AL, ACnt - 1);
      if AVert then Images[I].DY := 0 else Images[I].DX := 0;
    end;
    if AVert then Images[I].Row := A else Images[I].Col := A;
  end;
end;
