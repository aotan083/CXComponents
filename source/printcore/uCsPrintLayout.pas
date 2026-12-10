{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPrintLayout
  印刷の割り付け（設計書 TCsheet_Extension_Design.md 4.1）。印刷の設定（TCsPageSetup）とシートのデータから、
  ページの分け方を求める。画面を使わない（LCL なし）。
  単位はポイント。シートの列幅・行高は、本体の画素（拡大 100 %・96 dpi）の 0.75 倍。
  割り付けは文字の幅を使わないので、プレビューと PDF で、ページの切れ目は同じになる。 }
unit uCsPrintLayout;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Types, Math, uCsData, uCsPaint;

type
  ECsPrint = class(Exception);         // 印刷するものがない・PDF を書けない

  { 1 ページ。Cols・Rows は、描く列・行（シートの番号。見出しの繰り返し＋本体の順。非表示は入れない） }
  TCsPrintPage = record
    Cols, Rows: TIntegerDynArray;
    BodyC1, BodyC2, BodyR1, BodyR2: Integer;     // 本体（見出しの繰り返しを除く）の範囲
    TitleCols, TitleRows: Integer;               // Cols・Rows の先頭のうち、見出しの繰り返しの数
  end;
  TCsPrintPages = array of TCsPrintPage;

  TCsPrintLayout = class
  private
    FSheet: TCsSheetData;
    procedure FindRange;
    procedure FindTitles;
    function Segments(AVert: Boolean; AScale: Double): TIntegerDynArray;
    function SegFits(AVert: Boolean; AScale: Double; AMax: Integer): Boolean;
  public
    Setup: TCsPageSetup;
    DefFont: TCsFontSpec;                // セルの書式でフォントの名前・大きさがないとき
    SheetName, FileName: string;         // ヘッダー・フッターの &A・&F
    PrintTime: TDateTime;                // &D・&T
    PageW, PageH: Double;                // 用紙（向きを入れたもの）
    AreaL, AreaT, AreaW, AreaH: Double;  // 印刷できる所（用紙から余白を引いた所）
    Scale: Double;                       // 1 が 100 %
    ScalePct: Integer;
    HasRange: Boolean;
    Range: TCsRange;                     // 印刷する範囲
    TitleR1, TitleR2, TitleC1, TitleC2: Integer;   // 見出しの繰り返し（-1 はなし）
    HeadW, HeadH: Double;                // 行と列の見出しの幅・高さ（PrintHeadings のとき。拡大の前）
    Pages: TCsPrintPages;
    constructor Create(ASheet: TCsSheetData; const ADefFont: TCsFontSpec);
    { 割り付ける（設定やシートを変えたら、呼び直す） }
    procedure Build;
    function PageCount: Integer;
    function ColWidthPt(ACol: Integer): Double;      // 拡大の前。非表示は 0
    function RowHeightPt(ARow: Integer): Double;
    { ページの中の、列の左・行の上（拡大の前。表の左上（見出しの右下）が 0）。ページにない列・行は、近い所から幅を足して求める }
    function ColLeft(const APage: TCsPrintPage; ACol: Integer): Double;
    function RowTop(const APage: TCsPrintPage; ARow: Integer): Double;
    function TableWidth(const APage: TCsPrintPage): Double;
    function TableHeight(const APage: TCsPrintPage): Double;
    { 表の左上の、ページの上の位置（中央に置くを入れたもの。見出しの左上） }
    procedure PageOrigin(const APage: TCsPrintPage; out AX, AY: Double);
    property Sheet: TCsSheetData read FSheet;
  end;

const
  CsPtPerPx = 0.75;                      // 本体の画素（96 dpi）→ ポイント
  CsPtPerCm = 72 / 2.54;

{ ヘッダー・フッターの文字の差し込みを置き換える（&P &N &D &T &A &F &&。フォントの指定は読み飛ばす） }
function CsExpandHeaderText(const S: string; APage, APages: Integer; const ASheet, AFile: string; ATime: TDateTime): string;
{ '$A$1:$D$20'・'Sheet1!A1:D20' の最初の範囲（読めなければ False） }
function CsPrintParseRange(const AText: string; out R: TCsRange): Boolean;
{ 見出しの繰り返しの '$1:$2'・'$A:$B'（カンマで両方）を読む。ないものは -1 }
procedure CsPrintParseTitles(const AText: string; out AR1, AR2, AC1, AC2: Integer);

implementation

function StripSheet(const S: string): string;
var
  K: Integer;
begin
  Result := Trim(S);
  K := Result.LastIndexOf('!');
  if K >= 0 then Result := Copy(Result, K + 2, MaxInt);
  Result := StringReplace(Result, '$', '', [rfReplaceAll]);
end;

function CsPrintParseRange(const AText: string; out R: TCsRange): Boolean;
var
  Parts: TStringArray;
begin
  R := CsRange(0, 0, 0, 0);
  Parts := AText.Split([',']);
  if Length(Parts) = 0 then Exit(False);
  Result := CsRangeFromText(StripSheet(Parts[0]), R);
end;

function ColNo(const S: string; out V: Integer): Boolean;
var
  I: Integer;
begin
  V := 0;
  Result := S <> '';
  for I := 1 to Length(S) do
    if UpCase(S[I]) in ['A'..'Z'] then V := V * 26 + Ord(UpCase(S[I])) - Ord('A') + 1
    else Exit(False);
  Dec(V);
end;

procedure CsPrintParseTitles(const AText: string; out AR1, AR2, AC1, AC2: Integer);
var
  Parts, Ab: TStringArray;
  I, A, B: Integer;
  P: string;
begin
  AR1 := -1; AR2 := -1; AC1 := -1; AC2 := -1;
  Parts := AText.Split([',']);
  for I := 0 to High(Parts) do
  begin
    P := StripSheet(Parts[I]);
    Ab := P.Split([':']);
    if Length(Ab) = 1 then begin SetLength(Ab, 2); Ab[1] := Ab[0]; end;
    if Length(Ab) <> 2 then Continue;
    if TryStrToInt(Ab[0], A) and TryStrToInt(Ab[1], B) and (A >= 1) and (B >= A) then
    begin
      AR1 := A - 1;
      AR2 := B - 1;
    end
    else if ColNo(Ab[0], A) and ColNo(Ab[1], B) and (A >= 0) and (B >= A) then
    begin
      AC1 := A;
      AC2 := B;
    end;
  end;
end;

function CsExpandHeaderText(const S: string; APage, APages: Integer; const ASheet, AFile: string; ATime: TDateTime): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '&') and (I < Length(S)) then
    begin
      C := UpCase(S[I + 1]);
      Inc(I, 2);
      case C of
        '&': Result := Result + '&';
        'P': Result := Result + IntToStr(APage);
        'N': Result := Result + IntToStr(APages);
        'D': Result := Result + FormatDateTime('yyyy/mm/dd', ATime);
        'T': Result := Result + FormatDateTime('hh:nn', ATime);
        'A': Result := Result + ASheet;
        'F': Result := Result + ExtractFileName(AFile);
        'Z': Result := Result + ExtractFilePath(AFile);
        '"':
          begin
            { &"フォント名,太字" は読み飛ばす }
            while (I <= Length(S)) and (S[I] <> '"') do Inc(I);
            Inc(I);
          end;
        '0'..'9':
          { &12 のような文字の大きさは読み飛ばす }
          while (I <= Length(S)) and (S[I] in ['0'..'9']) do Inc(I);
      else
        { &B &I &U &S &E &X &Y &K など（書式）は読み飛ばす。&K は色の 6 桁も }
        if C = 'K' then
          while (I <= Length(S)) and (S[I] in ['0'..'9', 'A'..'F', 'a'..'f', '+', '-']) do Inc(I);
      end;
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

{ ---------- TCsPrintLayout ---------- }

constructor TCsPrintLayout.Create(ASheet: TCsSheetData; const ADefFont: TCsFontSpec);
begin
  inherited Create;
  FSheet := ASheet;
  DefFont := ADefFont;
  if DefFont.Name = '' then DefFont.Name := 'BIZ UDGothic';
  if DefFont.Size <= 0 then DefFont.Size := 11;
  SheetName := ASheet.Name;
  PrintTime := Now;
  Scale := 1;
  ScalePct := 100;
end;

function TCsPrintLayout.PageCount: Integer;
begin
  Result := Length(Pages);
end;

function TCsPrintLayout.ColWidthPt(ACol: Integer): Double;
var
  W: Integer;
begin
  if FSheet.HidCols.ContainsKey(ACol) then Exit(0);
  if not FSheet.ColW.TryGetValue(ACol, W) then W := FSheet.DefW;
  Result := W * CsPtPerPx;
end;

function TCsPrintLayout.RowHeightPt(ARow: Integer): Double;
var
  H: Integer;
begin
  if FSheet.HidRows.ContainsKey(ARow) then Exit(0);
  if not FSheet.RowH.TryGetValue(ARow, H) then
    if not FSheet.AutoH.TryGetValue(ARow, H) then H := FSheet.DefH;
  Result := H * CsPtPerPx;
end;

{ 印刷の範囲：印刷範囲の名前、なければ使っている所（最初のセルから）と、画像・浮かぶ物の右下まで }
procedure TCsPrintLayout.FindRange;
var
  K: Int64;
  I, C, R: Integer;
  X: Double;
  U: TCsRange;
  First: Boolean;

  procedure Grow(ACol, ARow: Integer);
  begin
    if First then
    begin
      Range := CsRange(ACol, ARow, ACol, ARow);
      First := False;
      Exit;
    end;
    Range.Col1 := Min(Range.Col1, ACol);
    Range.Row1 := Min(Range.Row1, ARow);
    Range.Col2 := Max(Range.Col2, ACol);
    Range.Row2 := Max(Range.Row2, ARow);
  end;

  { 置いた物の右下のセル（ずれ・大きさは点） }
  procedure GrowAnchor(ACol, ARow, ADX, ADY, AW, AH: Integer);
  begin
    Grow(ACol, ARow);
    C := ACol;
    X := ADX + AW;
    while (C < CsMaxCols - 1) and (X > ColWidthPt(C) / CsPtPerPx) do
    begin
      X := X - ColWidthPt(C) / CsPtPerPx;
      Inc(C);
    end;
    R := ARow;
    X := ADY + AH;
    while (R < CsMaxRows - 1) and (X > RowHeightPt(R) / CsPtPerPx) do
    begin
      X := X - RowHeightPt(R) / CsPtPerPx;
      Inc(R);
    end;
    Grow(C, R);
  end;

begin
  HasRange := False;
  if CsPrintParseRange(FSheet.PrintArea, Range) then
  begin
    HasRange := True;
    Exit;
  end;
  First := True;
  U := FSheet.UsedRange;
  if (U.Col2 >= 0) and (U.Row2 >= 0) then
  begin
    for K in FSheet.Cells.Keys do
      Grow(Integer(K mod CsMaxCols), Integer(K div CsMaxCols));
    for I := 0 to FSheet.MergeCount - 1 do
    begin
      Grow(FSheet.Merges[I].Col1, FSheet.Merges[I].Row1);
      Grow(FSheet.Merges[I].Col2, FSheet.Merges[I].Row2);
    end;
  end;
  for I := 0 to FSheet.ImageCount - 1 do
    with FSheet.Images[I] do GrowAnchor(Col, Row, DX, DY, Width, Height);
  for I := 0 to FSheet.ObjCount - 1 do
    with FSheet.Objs[I] do GrowAnchor(Col, Row, DX, DY, Width, Height);
  HasRange := not First;
end;

procedure TCsPrintLayout.FindTitles;
begin
  CsPrintParseTitles(FSheet.PrintTitles, TitleR1, TitleR2, TitleC1, TitleC2);
end;

{ 列（AVert = False）か行の、ページの切れ目。結果は、各ページの始まりの番号の並び（最後に、終わりの次の番号） }
function TCsPrintLayout.Segments(AVert: Boolean; AScale: Double): TIntegerDynArray;
var
  A1, A2, I, N, T1, T2, BI: Integer;
  Avail, Used, Sz, TitleSz: Double;
  Breaks: TIntegerDynArray;

  function SizeOf_(AIdx: Integer): Double;
  begin
    if AVert then Result := RowHeightPt(AIdx) else Result := ColWidthPt(AIdx);
  end;

  function IsBreak(AIdx: Integer): Boolean;
  var
    J: Integer;
  begin
    Result := False;
    for J := 0 to High(Breaks) do
      if Breaks[J] = AIdx then Exit(True);
  end;

  procedure Add(AIdx: Integer);
  begin
    SetLength(Result, N + 1);
    Result[N] := AIdx;
    Inc(N);
  end;

begin
  Result := nil;
  N := 0;
  if AVert then
  begin
    A1 := Range.Row1; A2 := Range.Row2; T1 := TitleR1; T2 := TitleR2;
    Avail := AreaH / AScale - HeadH;
    Breaks := Setup.RowBreaks;
  end
  else
  begin
    A1 := Range.Col1; A2 := Range.Col2; T1 := TitleC1; T2 := TitleC2;
    Avail := AreaW / AScale - HeadW;
    Breaks := Setup.ColBreaks;
  end;
  TitleSz := 0;
  if T1 >= 0 then
    for I := T1 to T2 do TitleSz := TitleSz + SizeOf_(I);
  I := A1;
  BI := A1;
  Add(A1);
  Used := 0;
  if (T1 >= 0) and (A1 > T2) then Used := TitleSz;
  while I <= A2 do
  begin
    Sz := SizeOf_(I);
    if (I > BI) and (IsBreak(I) or ((Sz > 0) and (Used + Sz > Avail + 1E-6))) then
    begin
      Add(I);
      BI := I;
      Used := 0;
      if (T1 >= 0) and (I > T2) then Used := TitleSz;
    end;
    Used := Used + Sz;
    Inc(I);
  end;
  Add(A2 + 1);
end;

function TCsPrintLayout.SegFits(AVert: Boolean; AScale: Double; AMax: Integer): Boolean;
begin
  Result := (AMax <= 0) or (Length(Segments(AVert, AScale)) - 1 <= AMax);
end;

procedure TCsPrintLayout.Build;
var
  WMm, HMm, T: Double;
  CS, RS: TIntegerDynArray;
  I, J, K, N, Pct: Integer;

  function MakePage(ACi, ARi: Integer): TCsPrintPage;
  var
    C, R, M: Integer;
  begin
    Result := Default(TCsPrintPage);
    Result.BodyC1 := CS[ACi];
    Result.BodyC2 := CS[ACi + 1] - 1;
    Result.BodyR1 := RS[ARi];
    Result.BodyR2 := RS[ARi + 1] - 1;
    M := 0;
    if (TitleC1 >= 0) and (Result.BodyC1 > TitleC2) then
      for C := TitleC1 to TitleC2 do
        if ColWidthPt(C) > 0 then
        begin
          SetLength(Result.Cols, M + 1);
          Result.Cols[M] := C;
          Inc(M);
        end;
    Result.TitleCols := M;
    for C := Result.BodyC1 to Result.BodyC2 do
      if ColWidthPt(C) > 0 then
      begin
        SetLength(Result.Cols, M + 1);
        Result.Cols[M] := C;
        Inc(M);
      end;
    M := 0;
    if (TitleR1 >= 0) and (Result.BodyR1 > TitleR2) then
      for R := TitleR1 to TitleR2 do
        if RowHeightPt(R) > 0 then
        begin
          SetLength(Result.Rows, M + 1);
          Result.Rows[M] := R;
          Inc(M);
        end;
    Result.TitleRows := M;
    for R := Result.BodyR1 to Result.BodyR2 do
      if RowHeightPt(R) > 0 then
      begin
        SetLength(Result.Rows, M + 1);
        Result.Rows[M] := R;
        Inc(M);
      end;
  end;

begin
  Setup := FSheet.PageSetup;
  Pages := nil;
  CsPaperSizeMM(Setup.Paper, WMm, HMm);
  if Setup.Landscape then begin T := WMm; WMm := HMm; HMm := T; end;
  PageW := WMm * 72 / 25.4;
  PageH := HMm * 72 / 25.4;
  AreaL := Setup.MarginLeft * CsPtPerCm;
  AreaT := Setup.MarginTop * CsPtPerCm;
  AreaW := Max(36, PageW - (Setup.MarginLeft + Setup.MarginRight) * CsPtPerCm);
  AreaH := Max(36, PageH - (Setup.MarginTop + Setup.MarginBottom) * CsPtPerCm);
  if Setup.PrintHeadings then
  begin
    HeadW := 30;
    HeadH := 15;
  end
  else
  begin
    HeadW := 0;
    HeadH := 0;
  end;
  FindRange;
  FindTitles;
  if not HasRange then Exit;
  { 倍率 }
  if (Setup.FitWide > 0) or (Setup.FitTall > 0) then
  begin
    Pct := 100;
    while (Pct > 10) and not (SegFits(False, Pct / 100, Setup.FitWide) and SegFits(True, Pct / 100, Setup.FitTall)) do
      Dec(Pct);
  end
  else
    Pct := EnsureRange(Setup.Scale, 10, 400);
  ScalePct := Pct;
  Scale := Pct / 100;
  CS := Segments(False, Scale);
  RS := Segments(True, Scale);
  N := 0;
  SetLength(Pages, (Length(CS) - 1) * (Length(RS) - 1));
  if Setup.OverThenDown then
  begin
    for J := 0 to High(RS) - 1 do
      for I := 0 to High(CS) - 1 do
      begin
        Pages[N] := MakePage(I, J);
        Inc(N);
      end;
  end
  else
    for I := 0 to High(CS) - 1 do
      for J := 0 to High(RS) - 1 do
      begin
        Pages[N] := MakePage(I, J);
        Inc(N);
      end;
  { 全部が隠れた列・行のページは捨てる }
  K := 0;
  for I := 0 to N - 1 do
    if (Length(Pages[I].Cols) > Pages[I].TitleCols) and (Length(Pages[I].Rows) > Pages[I].TitleRows) then
    begin
      Pages[K] := Pages[I];
      Inc(K);
    end;
  SetLength(Pages, K);
end;

function TCsPrintLayout.ColLeft(const APage: TCsPrintPage; ACol: Integer): Double;
var
  I, C: Integer;
  X: Double;
begin
  X := 0;
  for I := 0 to High(APage.Cols) do
  begin
    if APage.Cols[I] = ACol then Exit(X);
    X := X + ColWidthPt(APage.Cols[I]);
  end;
  { ページにない列：本体の右より右なら、右の端から足す。左なら、本体の左の端から引く }
  if ACol > APage.BodyC2 then
  begin
    X := TableWidth(APage);
    for C := APage.BodyC2 + 1 to ACol - 1 do X := X + ColWidthPt(C);
  end
  else
  begin
    X := 0;
    for I := 0 to APage.TitleCols - 1 do X := X + ColWidthPt(APage.Cols[I]);
    for C := ACol to APage.BodyC1 - 1 do X := X - ColWidthPt(C);
  end;
  Result := X;
end;

function TCsPrintLayout.RowTop(const APage: TCsPrintPage; ARow: Integer): Double;
var
  I, R: Integer;
  Y: Double;
begin
  Y := 0;
  for I := 0 to High(APage.Rows) do
  begin
    if APage.Rows[I] = ARow then Exit(Y);
    Y := Y + RowHeightPt(APage.Rows[I]);
  end;
  if ARow > APage.BodyR2 then
  begin
    Y := TableHeight(APage);
    for R := APage.BodyR2 + 1 to ARow - 1 do Y := Y + RowHeightPt(R);
  end
  else
  begin
    Y := 0;
    for I := 0 to APage.TitleRows - 1 do Y := Y + RowHeightPt(APage.Rows[I]);
    for R := ARow to APage.BodyR1 - 1 do Y := Y - RowHeightPt(R);
  end;
  Result := Y;
end;

function TCsPrintLayout.TableWidth(const APage: TCsPrintPage): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(APage.Cols) do Result := Result + ColWidthPt(APage.Cols[I]);
end;

function TCsPrintLayout.TableHeight(const APage: TCsPrintPage): Double;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(APage.Rows) do Result := Result + RowHeightPt(APage.Rows[I]);
end;

procedure TCsPrintLayout.PageOrigin(const APage: TCsPrintPage; out AX, AY: Double);
begin
  AX := AreaL;
  AY := AreaT;
  if Setup.CenterH then AX := AX + Max(0, (AreaW - (TableWidth(APage) + HeadW) * Scale) / 2);
  if Setup.CenterV then AY := AY + Max(0, (AreaH - (TableHeight(APage) + HeadH) * Scale) / 2);
end;

end.
