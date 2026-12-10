{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：CSV の読み書き（設計書 11.2）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。
  2026-12-06：大量のデータ（1,000 万行）のために、速い作りに書き直した。読み方の決まり（区切り・" の扱い・改行）は前と同じ。
    読む：文字を 1 行ずつ取り出して、すぐセルに書く（全部の行を、いったん配列にためない）。
          欄は、" を含まなければ、1 文字ずつ足さずに、まとめて切り出す。
    書く：文字をためる入れ物に足していき、4 MB ごとにファイルへ書く（1 つの大きな文字列を作らない）。 }

{ ---- CSV（TCsheet 設計書 11.2） ---- }

function CsCsvField(const S: string): string;
begin
  if (Pos(',', S) > 0) or (Pos('"', S) > 0) or (Pos(#10, S) > 0) or (Pos(#13, S) > 0) then
    Result := '"' + StringReplace(S, '"', '""', [rfReplaceAll]) + '"'
  else
    Result := S;
end;

type
  { CSV の文字から、1 行ずつ欄を取り出す。F[0..Cnt-1] が、いまの行の欄 }
  TCsCsvScan = record
    S: string;
    P, N: Integer;
    F: TStringDynArray;
    Cnt: Integer;
  end;

procedure CsCsvInit(var Sc: TCsCsvScan; const AText: string);
begin
  Sc.S := AText;
  Sc.P := 1;
  Sc.N := Length(AText);
  Sc.F := nil;
  Sc.Cnt := 0;
end;

{ 次の 1 行を取り出す。もう行がなければ False。
  区切りは「,」、行の終わりは CR・LF・CRLF。" でかこんだ中では、区切りと改行は文字になり、"" は " 1 つになる。
  欄の途中の " も、かこみの始まり・終わりとして扱う（前の作りと同じ） }
function CsCsvNext(var Sc: TCsCsvScan): Boolean;
var
  Start, I: Integer;
  Cur: string;
  InQ: Boolean;

  procedure AddField(const AValue: string);
  begin
    if Sc.Cnt >= Length(Sc.F) then SetLength(Sc.F, Sc.Cnt * 2 + 8);
    Sc.F[Sc.Cnt] := AValue;
    Inc(Sc.Cnt);
  end;

begin
  Sc.Cnt := 0;
  if Sc.P > Sc.N then Exit(False);
  while True do
  begin
    { 欄を 1 つ }
    Start := Sc.P;
    I := Sc.P;
    while (I <= Sc.N) and not (Sc.S[I] in [',', #13, #10, '"']) do Inc(I);
    if (I <= Sc.N) and (Sc.S[I] = '"') then
    begin
      { " を含む欄（少ない）：かこみの中と外を、順に読む }
      Cur := Copy(Sc.S, Start, I - Start);
      InQ := False;
      while I <= Sc.N do
      begin
        if InQ then
        begin
          if Sc.S[I] = '"' then
          begin
            if (I < Sc.N) and (Sc.S[I + 1] = '"') then begin Cur := Cur + '"'; Inc(I); end
            else InQ := False;
            Inc(I);
          end
          else
          begin
            Start := I;
            while (I <= Sc.N) and (Sc.S[I] <> '"') do Inc(I);
            Cur := Cur + Copy(Sc.S, Start, I - Start);
          end;
        end
        else if Sc.S[I] = '"' then
        begin
          InQ := True;
          Inc(I);
        end
        else if Sc.S[I] in [',', #13, #10] then
          Break
        else
        begin
          Start := I;
          while (I <= Sc.N) and not (Sc.S[I] in [',', #13, #10, '"']) do Inc(I);
          Cur := Cur + Copy(Sc.S, Start, I - Start);
        end;
      end;
      AddField(Cur);
    end
    else
      AddField(Copy(Sc.S, Start, I - Start));
    if I > Sc.N then
    begin
      Sc.P := I;
      Break;
    end;
    case Sc.S[I] of
      ',': Sc.P := I + 1;
      #13:
        begin
          if (I < Sc.N) and (Sc.S[I + 1] = #10) then Inc(I);
          Sc.P := I + 1;
          Break;
        end;
    else
      begin                                  // #10
        Sc.P := I + 1;
        Break;
      end;
    end;
  end;
  Result := True;
end;

{ CSV の文字を、行と列に分ける（" でかこんだ中の、改行・カンマ・"" に対応） }
function CsParseCsv(const S: string): specialize TArray<TStringDynArray>;
var
  Sc: TCsCsvScan;
  Rw: Integer;
begin
  Result := nil;
  Rw := 0;
  CsCsvInit(Sc, S);
  while CsCsvNext(Sc) do
  begin
    if Rw >= Length(Result) then SetLength(Result, Max(16, Rw * 2));
    Result[Rw] := Copy(Sc.F, 0, Sc.Cnt);
    Inc(Rw);
  end;
  SetLength(Result, Rw);
end;

{ UTF-8 として正しい並びか }
function CsIsValidUtf8(const S: string): Boolean;
var
  I, N, Need: Integer;
  B: Byte;
begin
  Result := False;
  I := 1;
  N := Length(S);
  while I <= N do
  begin
    B := Ord(S[I]);
    if B < $80 then Need := 0
    else if (B >= $C2) and (B <= $DF) then Need := 1
    else if (B >= $E0) and (B <= $EF) then Need := 2
    else if (B >= $F0) and (B <= $F4) then Need := 3
    else Exit;
    if I + Need > N then Exit;
    while Need > 0 do
    begin
      Inc(I);
      if (Ord(S[I]) and $C0) <> $80 then Exit;
      Dec(Need);
    end;
    Inc(I);
  end;
  Result := True;
end;

procedure CsSaveCsv(ASheet: TCsSheetData; const AFileName: string; const ARange: TCsRange; AEncoding: TCsEncoding);
const
  FlushAt = 4 * 1024 * 1024;
var
  F: TFileStream;
  Buf: string;
  BLen: Integer;
  R, C: Integer;
  X: TCsCell;
  Bom: string;

  procedure Put(const AText: string);
  var
    L: Integer;
  begin
    L := Length(AText);
    if L = 0 then Exit;
    if BLen + L > Length(Buf) then SetLength(Buf, Max(Length(Buf) * 2, BLen + L + FlushAt));
    Move(AText[1], Buf[BLen + 1], L);
    Inc(BLen, L);
  end;

  procedure FlushBuf;
  var
    Chunk: string;
  begin
    if BLen = 0 then Exit;
    if AEncoding = ceCp932 then
    begin
      Chunk := UTF8ToCP932(Copy(Buf, 1, BLen));     // 行の終わりで切るので、文字の途中では切れない
      if Chunk <> '' then F.WriteBuffer(Chunk[1], Length(Chunk));
    end
    else
      F.WriteBuffer(Buf[1], BLen);
    BLen := 0;
  end;

begin
  ASheet.CheckRange(ARange);
  F := TFileStream.Create(AFileName, fmCreate);
  try
    if AEncoding in [ceUtf8Bom, ceAuto] then
    begin
      Bom := #$EF#$BB#$BF;
      F.WriteBuffer(Bom[1], 3);
    end;
    SetLength(Buf, FlushAt * 2);
    BLen := 0;
    for R := ARange.Row1 to ARange.Row2 do
    begin
      for C := ARange.Col1 to ARange.Col2 do
      begin
        if C > ARange.Col1 then Put(',');
        if ASheet.Cells.TryGetValue(ASheet.CellKey(C, R), X) and (X.Kind <> ckEmpty) then Put(CsCsvField(X.Raw));
      end;
      Put(#13#10);
      if BLen >= FlushAt then FlushBuf;
    end;
    FlushBuf;
  finally
    F.Free;
  end;
end;

procedure CsSaveCsv(ASheet: TCsSheetData; const AFileName: string; AEncoding: TCsEncoding);
var
  U: TCsRange;
begin
  U := ASheet.UsedRange;
  if (U.Col2 < 0) or (U.Row2 < 0) then U := CsRange(0, 0, 0, 0);
  CsSaveCsv(ASheet, AFileName, U, AEncoding);
end;

function CsLoadCsvEx(ASheet: TCsSheetData; const AFileName: string; AStartCol, AStartRow: Integer; AEncoding: TCsEncoding;
  AToday: TDateTime; ACheck: TCsFormulaCheck; out ABox: TCsRange; out AAny: Boolean): Integer;
var
  F: TFileStream;
  Txt: string;
  Sc: TCsCsvScan;
  R, C, Dropped, Rw, Cl: Integer;
begin
  ABox := CsRange(0, 0, 0, 0);
  AAny := False;
  ASheet.CheckRange(CsRange(AStartCol, AStartRow, AStartCol, AStartRow));
  F := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Txt, F.Size);
    if F.Size > 0 then F.ReadBuffer(Txt[1], F.Size);
  finally
    F.Free;
  end;
  { 文字コード：BOM があれば UTF-8。なければ UTF-8 として検査し、正しくなければ CP932 }
  if (Length(Txt) >= 3) and (Txt[1] = #$EF) and (Txt[2] = #$BB) and (Txt[3] = #$BF) then
  begin
    Delete(Txt, 1, 3);
    if AEncoding = ceCp932 then Txt := UTF8ToCP932(Txt);
  end
  else
    case AEncoding of
      ceCp932: Txt := CP932ToUTF8(Txt);
      ceAuto: if not CsIsValidUtf8(Txt) then Txt := CP932ToUTF8(Txt);
    end;
  CsCsvInit(Sc, Txt);
  Txt := '';                                  // 文字は Sc が持つ（2 つ持たない）
  Dropped := 0;
  R := 0;
  ASheet.BeginOp;
  try
    while CsCsvNext(Sc) do
    begin
      Rw := AStartRow + R;
      for C := 0 to Sc.Cnt - 1 do
      begin
        Cl := AStartCol + C;
        if (Cl >= ASheet.ColCount) or (Rw >= ASheet.RowCount) then
        begin
          if Sc.F[C] <> '' then Inc(Dropped);
          Continue;
        end;
        ASheet.WriteCell(Cl, Rw, Sc.F[C], AToday, ACheck);
        if not AAny then begin ABox := CsRange(Cl, Rw, Cl, Rw); AAny := True; end
        else
        begin
          if Cl > ABox.Col2 then ABox.Col2 := Cl;
          if Rw > ABox.Row2 then ABox.Row2 := Rw;
        end;
      end;
      Inc(R);
    end;
  finally
    ASheet.EndOp;
  end;
  Result := Dropped;
end;

function CsLoadCsv(ASheet: TCsSheetData; const AFileName: string; AStartCol, AStartRow: Integer; AEncoding: TCsEncoding): Integer;
var
  B: TCsRange;
  A: Boolean;
begin
  Result := CsLoadCsvEx(ASheet, AFileName, AStartCol, AStartRow, AEncoding, 0, nil, B, A);
end;
