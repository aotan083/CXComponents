{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsChart
  グラフ（設計書 TCsheet_Extension_Design.md 6 章）。シートの上に浮かぶ物 TCsObj の子で、種類の名前は 'chart'。
  種類：縦棒・横棒（集合・積み上げ・100 % 積み上げ）・折れ線（印なし・あり）・面・円・ドーナツ・散布図（印だけ・線つき）。
  系列は、セルの範囲の参照（Sheet1!$B$2:$B$10）で持つ。描くときに、ブックから値を集める。
  描くのは、描く先（TCsPainter）に、ポイントの座標で。自分で描く（ほかのグラフの部品は使わない）ので、
  画面・印刷プレビュー・PDF が同じ見た目になる。文字の回転ができない描く先なので、縦の軸の題は、軸の上に横書きで置く。
  .cxls は JSON（DoSave・DoLoad）、xlsx は xdr:graphicFrame と xl/charts/chartN.xml（c:chartSpace）の読み手・書き手を登録する。
  このユニットを uses すると、種類 'chart' と xlsx の読み書きが登録される。LCL を使わない。 }
unit uCsChart;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, StrUtils, fpjson, laz2_dom, LazUTF8, GraphType, uCsfRefs, uCsData, uCsPaint, uCsDataFile;

type
  TCsChartType = (ctColClustered, ctColStacked, ctColPercent, ctBarClustered, ctBarStacked, ctBarPercent,
    ctLine, ctLineMarker, ctArea, ctPie, ctDoughnut, ctScatter, ctScatterLine);
  TCsLegendPos = (lgNone, lgTop, lgBottom, lgLeft, lgRight);
  TCsDblArr = array of Double;
  TCsStrArr = array of string;

  { 系列 1 つ。名前は、文字（Name）かセルの参照（NameRef。あれば先）。Color が CsClNone なら、並びの色 }
  TCsChartSeries = record
    Name: string;
    NameRef: string;
    CatRef: string;                    // 項目（横軸の文字）の範囲。散布図では使わない
    ValRef: string;                    // 値の範囲（散布図は Y）
    XRef: string;                      // 散布図の X の範囲
    Color: TCsColor;
  end;

  TCsChart = class(TCsObj)
  public
    ChartType: TCsChartType;
    Series: array of TCsChartSeries;
    Title: string;
    CatTitle: string;                  // 項目の軸の題（縦棒は下、横棒は左）。散布図は X の軸の題
    ValTitle: string;                  // 値の軸の題（縦棒は左、横棒は下）。散布図は Y の軸の題
    Legend: TCsLegendPos;
    DataLabels: Boolean;
    GridLines: Boolean;
    ValMinAuto, ValMaxAuto: Boolean;
    ValMin, ValMax: Double;
    ValMajor: Double;                  // 目盛りの間隔。0 は自動
    ValFormat: string;                 // 値の軸の表示形式。'' は自動
    FontName: string;                  // '' は、描く先の既定
    constructor Create; override;
    function AddSeries(const ANameRef, ACatRef, AValRef: string): Integer;
    function IsHorizontal: Boolean;    // 横棒
    function IsPie: Boolean;           // 円・ドーナツ
    function IsScatter: Boolean;
    procedure DoSave(AObj: TJSONObject); override;
    procedure DoLoad(AObj: TJSONObject); override;
    procedure Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook); override;
    function AdjustRefs(const AEdit: TCsfEdit; const AHome: string): Boolean; override;
  end;

const
  CsChartTypeNames: array[TCsChartType] of string =
    ('colClustered', 'colStacked', 'colPercent', 'barClustered', 'barStacked', 'barPercent',
     'line', 'lineMarker', 'area', 'pie', 'doughnut', 'scatter', 'scatterLine');
  CsLegendNames: array[TCsLegendPos] of string = ('none', 'top', 'bottom', 'left', 'right');

function CsChartTypeFromName(const AName: string; out AType: TCsChartType): Boolean;
{ 既定の大きさ（ポイント） }
procedure CsChartDefaultSize(out AWidth, AHeight: Integer);
{ 系列の並びの色（自分で決めた 8 色）。AIndex は 0 から }
function CsChartPaletteColor(AIndex: Integer): TCsColor;
{ 範囲の参照（'Sheet1'!$A$1:$B$5 など）を、シート名と範囲に分ける }
function CsChartParseRef(const ARef: string; out ASheet: string; out ARange: TCsRange): Boolean;
{ シート名と範囲から、参照（Sheet1!$A$1:$B$5）の文字を作る }
function CsChartRefText(const ASheet: string; const ARange: TCsRange): string;
{ 範囲の中のセルを、行の順に集める。数でないセルは NaN（Nums）。Texts は表示の文字。見つからなければ False }
function CsChartRefCells(ABook: TCsWorkbook; const ARef: string; out ANums: TCsDblArr; out ATexts: TCsStrArr): Boolean;
{ 選んでいる範囲から系列を作る（いまの系列は消す）。範囲の 1 行目と 1 列目を、見出しとみなす。
  数だけの範囲（見出しがない）なら、見出しなしで作る。系列は、行より列が多ければ行ごと、そうでなければ列ごと }
procedure CsChartSeriesFromRange(AChart: TCsChart; ASheet: TCsSheetData; const ARange: TCsRange);

function CsChartXlsxRead(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
function CsChartXlsxWrite(AObj: TCsObj; ACtx: TCsXlsxPartWriter): string;

implementation

uses
  uCsfTypes;

type
  TSerData = record
    Name: string;
    V, X: TCsDblArr;
    Color: TCsColor;
  end;
  TSerDataArr = array of TSerData;

const
  Ell: string = '…';
  ClNone = TGraphicsColor($1FFFFFFF);
  ClWhite = TGraphicsColor($FFFFFF);
  ClGrid = TGraphicsColor($D9D9D9);
  ClAxis = TGraphicsColor($808080);
  ClText = TGraphicsColor($404040);

{ ---------- 小さな道具 ---------- }

function CsChartTypeFromName(const AName: string; out AType: TCsChartType): Boolean;
var
  T: TCsChartType;
begin
  Result := False;
  for T := Low(TCsChartType) to High(TCsChartType) do
    if SameText(CsChartTypeNames[T], AName) then
    begin
      AType := T;
      Exit(True);
    end;
end;

procedure CsChartDefaultSize(out AWidth, AHeight: Integer);
begin
  AWidth := 400;
  AHeight := 260;
end;

function CsChartPaletteColor(AIndex: Integer): TCsColor;
const
  Pal: array[0..7] of Cardinal = ($3C6EB4, $E08A2E, $4E9F5D, $C94B4B, $8060A9, $2E9AA6, $C9A227, $7F8C8D);   // RGB
var
  C: Cardinal;
begin
  C := Pal[((AIndex mod 8) + 8) mod 8];
  Result := CsRGB((C shr 16) and $FF, (C shr 8) and $FF, C and $FF);
end;

function DblText(AValue: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := FloatToStrF(AValue, ffGeneral, 15, 0, FS);
end;

function ParseDbl(const S: string; ADef: Double): Double;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  Result := StrToFloatDef(Trim(S), ADef, FS);
end;

{ ---------- 範囲の参照 ---------- }

function CsChartParseRef(const ARef: string; out ASheet: string; out ARange: TCsRange): Boolean;
var
  S, Sh, Rg: string;
  I: Integer;
begin
  Result := False;
  ASheet := '';
  ARange := CsRange(0, 0, 0, 0);
  S := Trim(ARef);
  if (S <> '') and (S[1] = '=') then Delete(S, 1, 1);
  if S = '' then Exit;
  I := LastDelimiter('!', S);
  if I = 0 then Exit;
  Sh := Copy(S, 1, I - 1);
  Rg := Copy(S, I + 1, MaxInt);
  if (Length(Sh) >= 2) and (Sh[1] = '''') and (Sh[Length(Sh)] = '''') then
    Sh := StringReplace(Copy(Sh, 2, Length(Sh) - 2), '''''', '''', [rfReplaceAll]);
  Rg := StringReplace(Rg, '$', '', [rfReplaceAll]);
  if not CsRangeFromText(Rg, ARange) then Exit;
  ASheet := Sh;
  Result := True;
end;

function AbsA1(const A1: string): string;       // A1 → $A$1
var
  I: Integer;
  L, D: string;
begin
  L := '';
  D := '';
  for I := 1 to Length(A1) do
    if A1[I] in ['0'..'9'] then D := D + A1[I] else L := L + A1[I];
  Result := '$' + L + '$' + D;
end;

function CsChartRefText(const ASheet: string; const ARange: TCsRange): string;
var
  Sh: string;
  NeedQ: Boolean;
  I: Integer;
  T: string;
  P: Integer;
begin
  NeedQ := ASheet = '';
  for I := 1 to Length(ASheet) do
    if not (ASheet[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then NeedQ := True;
  if (ASheet <> '') and (ASheet[1] in ['0'..'9']) then NeedQ := True;
  if NeedQ then Sh := '''' + StringReplace(ASheet, '''', '''''', [rfReplaceAll]) + '''' else Sh := ASheet;
  T := CsRangeText(ARange);
  P := Pos(':', T);
  if P = 0 then Result := Sh + '!' + AbsA1(T)
  else Result := Sh + '!' + AbsA1(Copy(T, 1, P - 1)) + ':' + AbsA1(Copy(T, P + 1, MaxInt));
end;

function CsChartRefCells(ABook: TCsWorkbook; const ARef: string; out ANums: TCsDblArr; out ATexts: TCsStrArr): Boolean;
var
  Sh: string;
  R: TCsRange;
  Idx, C, Rw, N: Integer;
  S: TCsSheetData;
  V: TCsfValue;
begin
  Result := False;
  ANums := nil;
  ATexts := nil;
  if ABook = nil then Exit;
  if not CsChartParseRef(ARef, Sh, R) then Exit;
  Idx := ABook.SheetIndexOf(Sh);
  if Idx < 0 then Exit;
  S := ABook.SheetAt(Idx);
  if S = nil then Exit;
  N := (R.Col2 - R.Col1 + 1) * (R.Row2 - R.Row1 + 1);
  if (N <= 0) or (N > 100000) then Exit;
  SetLength(ANums, N);
  SetLength(ATexts, N);
  N := 0;
  for Rw := R.Row1 to R.Row2 do
    for C := R.Col1 to R.Col2 do
    begin
      V := ABook.GetValue(Idx, C, Rw);
      if V.Kind = vkNumber then ANums[N] := V.Num else ANums[N] := NaN;
      ATexts[N] := S.CellText(C, Rw);
      Inc(N);
    end;
  Result := True;
end;

{ ---------- TCsChart：データ ---------- }

constructor TCsChart.Create;
begin
  inherited Create;
  Kind := 'chart';
  Width := 400;
  Height := 260;
  ChartType := ctColClustered;
  Series := nil;
  Legend := lgRight;
  GridLines := True;
  ValMinAuto := True;
  ValMaxAuto := True;
  ValMin := 0;
  ValMax := 100;
end;

function TCsChart.AddSeries(const ANameRef, ACatRef, AValRef: string): Integer;
begin
  Result := Length(Series);
  SetLength(Series, Result + 1);
  Series[Result].Name := '';
  Series[Result].NameRef := ANameRef;
  Series[Result].CatRef := ACatRef;
  Series[Result].ValRef := AValRef;
  Series[Result].XRef := '';
  Series[Result].Color := CsClNone;
end;

function TCsChart.IsHorizontal: Boolean;
begin
  Result := ChartType in [ctBarClustered, ctBarStacked, ctBarPercent];
end;

function TCsChart.IsPie: Boolean;
begin
  Result := ChartType in [ctPie, ctDoughnut];
end;

function TCsChart.IsScatter: Boolean;
begin
  Result := ChartType in [ctScatter, ctScatterLine];
end;

procedure TCsChart.DoSave(AObj: TJSONObject);
var
  A: TJSONArray;
  O: TJSONObject;
  I: Integer;
begin
  AObj.Add('type', CsChartTypeNames[ChartType]);
  A := TJSONArray.Create;
  for I := 0 to High(Series) do
  begin
    O := TJSONObject.Create;
    if Series[I].Name <> '' then O.Add('name', Series[I].Name);
    if Series[I].NameRef <> '' then O.Add('nameRef', Series[I].NameRef);
    if Series[I].CatRef <> '' then O.Add('cat', Series[I].CatRef);
    if Series[I].ValRef <> '' then O.Add('val', Series[I].ValRef);
    if Series[I].XRef <> '' then O.Add('x', Series[I].XRef);
    if Series[I].Color <> CsClNone then O.Add('color', Int64(Series[I].Color));
    A.Add(O);
  end;
  AObj.Add('series', A);
  if Title <> '' then AObj.Add('title', Title);
  if CatTitle <> '' then AObj.Add('catTitle', CatTitle);
  if ValTitle <> '' then AObj.Add('valTitle', ValTitle);
  AObj.Add('legend', CsLegendNames[Legend]);
  if DataLabels then AObj.Add('dataLabels', True);
  if not GridLines then AObj.Add('grid', False);
  if not ValMinAuto then AObj.Add('valMin', ValMin);
  if not ValMaxAuto then AObj.Add('valMax', ValMax);
  if ValMajor > 0 then AObj.Add('valMajor', ValMajor);
  if ValFormat <> '' then AObj.Add('valFormat', ValFormat);
  if FontName <> '' then AObj.Add('font', FontName);
end;

procedure TCsChart.DoLoad(AObj: TJSONObject);
var
  T: TCsChartType;
  L: TCsLegendPos;
  A: TJSONArray;
  O: TJSONObject;
  I: Integer;
  V: TJSONData;
  S: string;
begin
  if CsChartTypeFromName(AObj.Get('type', 'colClustered'), T) then ChartType := T else ChartType := ctColClustered;
  Series := nil;
  V := AObj.Find('series');
  if (V <> nil) and (V is TJSONArray) then
  begin
    A := TJSONArray(V);
    SetLength(Series, A.Count);
    for I := 0 to A.Count - 1 do
    begin
      Series[I].Name := '';
      Series[I].NameRef := '';
      Series[I].CatRef := '';
      Series[I].ValRef := '';
      Series[I].XRef := '';
      Series[I].Color := CsClNone;
      if A.Items[I] is TJSONObject then
      begin
        O := TJSONObject(A.Items[I]);
        Series[I].Name := O.Get('name', '');
        Series[I].NameRef := O.Get('nameRef', '');
        Series[I].CatRef := O.Get('cat', '');
        Series[I].ValRef := O.Get('val', '');
        Series[I].XRef := O.Get('x', '');
        if O.Find('color') <> nil then Series[I].Color := TCsColor(O.Get('color', Int64(CsClNone)));
      end;
    end;
  end;
  Title := AObj.Get('title', '');
  CatTitle := AObj.Get('catTitle', '');
  ValTitle := AObj.Get('valTitle', '');
  Legend := lgRight;
  S := AObj.Get('legend', 'right');
  for L := Low(TCsLegendPos) to High(TCsLegendPos) do
    if SameText(CsLegendNames[L], S) then Legend := L;
  DataLabels := AObj.Get('dataLabels', False);
  GridLines := AObj.Get('grid', True);
  ValMinAuto := AObj.Find('valMin') = nil;
  ValMaxAuto := AObj.Find('valMax') = nil;
  ValMin := AObj.Get('valMin', 0.0);
  ValMax := AObj.Get('valMax', 100.0);
  ValMajor := Max(0, AObj.Get('valMajor', 0.0));
  ValFormat := AObj.Get('valFormat', '');
  FontName := AObj.Get('font', '');
end;

function TCsChart.AdjustRefs(const AEdit: TCsfEdit; const AHome: string): Boolean;
var
  I: Integer;

  procedure Adj(var ARef: string);
  var
    S: string;
    Ch: Boolean;
  begin
    if ARef = '' then Exit;
    S := CsfAdjustFormula('=' + ARef, AHome, AEdit, Ch);
    if not Ch then Exit;
    if (S <> '') and (S[1] = '=') then Delete(S, 1, 1);
    ARef := S;
    Result := True;
  end;

begin
  Result := False;
  for I := 0 to High(Series) do
  begin
    Adj(Series[I].NameRef);
    Adj(Series[I].CatRef);
    Adj(Series[I].ValRef);
    Adj(Series[I].XRef);
  end;
end;

procedure CsChartSeriesFromRange(AChart: TCsChart; ASheet: TCsSheetData; const ARange: TCsRange);
var
  Sh: string;
  R: TCsRange;
  RowHead, ColHead, AnyText: Boolean;
  C, Rw, NC, NR, R0: Integer;

  function IsNum(ACol, ARow: Integer): Boolean;
  var
    D: Double;
    S: string;
  begin
    S := ASheet.Cell[ACol, ARow];
    if (S <> '') and (S[1] = '=') then Exit(True);        // 式は、数とみなす
    Result := CsTryFloat(S, D);
  end;

  function Ref(AC1, AR1, AC2, AR2: Integer): string;
  begin
    Result := CsChartRefText(Sh, CsRange(AC1, AR1, AC2, AR2));
  end;

begin
  AChart.Series := nil;
  Sh := ASheet.Name;
  R := ARange;
  NC := R.Col2 - R.Col1 + 1;
  NR := R.Row2 - R.Row1 + 1;
  if (NC < 1) or (NR < 1) then Exit;
  { 1 行目に数がなければ、系列の名前の行。1 列目（名前の行を除く）が数でなく、文字があれば、項目の列 }
  RowHead := NR > 1;
  if RowHead then
    for C := R.Col1 to R.Col2 do
      if IsNum(C, R.Row1) then RowHead := False;
  R0 := R.Row1;
  if RowHead then Inc(R0);
  ColHead := NC > 1;
  AnyText := False;
  if ColHead then
    for Rw := R0 to R.Row2 do
    begin
      if IsNum(R.Col1, Rw) then ColHead := False;
      if ASheet.Cell[R.Col1, Rw] <> '' then AnyText := True;
    end;
  ColHead := ColHead and AnyText;
  for C := R.Col1 + Ord(ColHead) to R.Col2 do
  begin
    if RowHead then
      AChart.AddSeries(Ref(C, R.Row1, C, R.Row1), '', Ref(C, R0, C, R.Row2))
    else
      AChart.AddSeries('', '', Ref(C, R0, C, R.Row2));
    if ColHead then AChart.Series[High(AChart.Series)].CatRef := Ref(R.Col1, R0, R.Col1, R.Row2);
  end;
end;

{ ---------- 描く：値を集める ---------- }

function SeriesName(ABook: TCsWorkbook; const S: TCsChartSeries; AIndex: Integer): string;
var
  N: TCsDblArr;
  T: TCsStrArr;
begin
  Result := S.Name;
  if (S.NameRef <> '') and CsChartRefCells(ABook, S.NameRef, N, T) and (Length(T) > 0) then Result := T[0];
  if Result = '' then Result := 'Series' + IntToStr(AIndex + 1);
end;

function NiceStep(ARange: Double; ATicks: Integer): Double;
var
  Raw, Mag, Norm: Double;
begin
  if ARange <= 0 then Exit(1);
  Raw := ARange / Max(1, ATicks);
  Mag := Power(10, Floor(Log10(Raw)));
  Norm := Raw / Mag;
  if Norm <= 1 then Result := 1
  else if Norm <= 2 then Result := 2
  else if Norm <= 5 then Result := 5
  else Result := 10;
  Result := Result * Mag;
end;

{ 目盛りの範囲と間隔を決める。AFixMin・AFixMax：利用者が決めた値 }
procedure NiceAxis(AMin, AMax: Double; AUseMin, AUseMax: Boolean; AFixMin, AFixMax, AMajor: Double; out Lo, Hi, Step: Double);
begin
  if AUseMin then AMin := AFixMin;
  if AUseMax then AMax := AFixMax;
  if AMax < AMin then AMax := AMin;
  if AMax - AMin < 1E-12 then
  begin
    if not AUseMax then AMax := AMax + Max(1, Abs(AMax) * 0.1);
    if not AUseMin then AMin := AMin - Max(1, Abs(AMin) * 0.1) * Ord(AMin <> 0) ;
    if AMax - AMin < 1E-12 then AMax := AMin + 1;
  end;
  if AMajor > 0 then Step := AMajor else Step := NiceStep(AMax - AMin, 6);
  if AUseMin then Lo := AMin else Lo := Floor(AMin / Step + 1E-9) * Step;
  if AUseMax then Hi := AMax else Hi := Ceil(AMax / Step - 1E-9) * Step;
  if Hi - Lo < 1E-12 then Hi := Lo + Step;
end;

function TickText(ABook: TCsWorkbook; AValue, AStep: Double; const AFmt: string): string;
var
  Dg: Integer;
  V: Double;
begin
  if Abs(AStep) > 0 then Dg := Max(0, 3 - Floor(Log10(Abs(AStep)))) else Dg := 6;
  V := RoundTo(AValue, -Min(Dg, 10));
  if Abs(V) < 1E-12 then V := 0;
  if AFmt = '' then Result := CsFormatNumber(V, 'General')
  else Result := CsFormatNumber(V, AFmt);
end;

{ ---------- 描く ---------- }

type
  { 1 回描く間の状態。TCsChart.Paint が作って、使って、消す }
  TChartDrawer = class
  public
    P: TCsPainter;
    C: TCsChart;
    Book: TCsWorkbook;
    R: TCsRectF;
    Cats: TCsStrArr;
    NCat: Integer;
    Ser: TSerDataArr;
    FTitle, FAxis, FLeg: TCsFontSpec;
    Plot: TCsRectF;
    constructor Create(AP: TCsPainter; AC: TCsChart; ABook: TCsWorkbook; const AR: TCsRectF);
    procedure Run;
  private
    procedure Gather;
    function Font(ASize: Double; ABold: Boolean): TCsFontSpec;
    function TW(const S: string; const F: TCsFontSpec): Double;
    function LineH(const F: TCsFontSpec): Double;
    procedure TextTL(X, Y: Double; const S: string; const F: TCsFontSpec);
    function Ellipsize(const S: string; const F: TCsFontSpec; AWidth: Double): string;
    function SerColor(I: Integer): TCsColor;
    procedure DrawLegend(var AInner: TCsRectF);
    procedure DrawCartesian(const AInner: TCsRectF);
    procedure DrawPie(const AInner: TCsRectF);
    procedure NoData(const AInner: TCsRectF);
    procedure Marker(X, Y, S: Double; AIndex: Integer; AColor: TCsColor);
    function LabelText(AValue: Double): string;
  end;

constructor TChartDrawer.Create(AP: TCsPainter; AC: TCsChart; ABook: TCsWorkbook; const AR: TCsRectF);
begin
  inherited Create;
  P := AP;
  C := AC;
  Book := ABook;
  R := AR;
end;

function TChartDrawer.Font(ASize: Double; ABold: Boolean): TCsFontSpec;
begin
  Result := CsFontSpec(C.FontName, ASize, ClText);
  Result.Bold := ABold;
end;

function TChartDrawer.TW(const S: string; const F: TCsFontSpec): Double;
begin
  Result := P.TextWidth(S, F);
end;

function TChartDrawer.LineH(const F: TCsFontSpec): Double;
begin
  Result := P.TextAscent(F) + P.TextDescent(F);
end;

procedure TChartDrawer.TextTL(X, Y: Double; const S: string; const F: TCsFontSpec);
begin
  if S <> '' then P.Text(X, Y + P.TextAscent(F), S, F);
end;

function TChartDrawer.Ellipsize(const S: string; const F: TCsFontSpec; AWidth: Double): string;
var
  N: Integer;
begin
  Result := S;
  if (AWidth <= 0) or (TW(S, F) <= AWidth) then Exit;
  N := UTF8Length(S);
  while (N > 1) and (TW(UTF8Copy(S, 1, N) + Ell, F) > AWidth) do Dec(N);
  Result := UTF8Copy(S, 1, N) + Ell;
end;

function TChartDrawer.SerColor(I: Integer): TCsColor;
begin
  if (I <= High(Ser)) and (Ser[I].Color <> CsClNone) then Result := Ser[I].Color
  else Result := CsChartPaletteColor(I);
end;

function TChartDrawer.LabelText(AValue: Double): string;
begin
  Result := CsFormatNumber(RoundTo(AValue, -8), 'General');
end;

procedure TChartDrawer.Gather;
var
  I, J, N: Integer;
  Nums: TCsDblArr;
  Txt: TCsStrArr;
  MaxN: Integer;
begin
  Ser := nil;
  SetLength(Ser, Length(C.Series));
  MaxN := 0;
  for I := 0 to High(C.Series) do
  begin
    Ser[I].Name := SeriesName(Book, C.Series[I], I);
    Ser[I].Color := C.Series[I].Color;
    Ser[I].V := nil;
    Ser[I].X := nil;
    if CsChartRefCells(Book, C.Series[I].ValRef, Nums, Txt) then Ser[I].V := Nums;
    if C.IsScatter then
    begin
      if CsChartRefCells(Book, C.Series[I].XRef, Nums, Txt) then Ser[I].X := Nums;
      { X がなければ、1, 2, 3 … }
      if Length(Ser[I].X) = 0 then
      begin
        SetLength(Ser[I].X, Length(Ser[I].V));
        for J := 0 to High(Ser[I].X) do Ser[I].X[J] := J + 1;
      end;
    end;
    if Length(Ser[I].V) > MaxN then MaxN := Length(Ser[I].V);
  end;
  NCat := MaxN;
  Cats := nil;
  SetLength(Cats, NCat);
  for J := 0 to NCat - 1 do Cats[J] := IntToStr(J + 1);
  { 項目の文字：最初に項目の範囲がある系列から }
  for I := 0 to High(C.Series) do
    if (C.Series[I].CatRef <> '') and CsChartRefCells(Book, C.Series[I].CatRef, Nums, Txt) then
    begin
      N := Min(NCat, Length(Txt));
      for J := 0 to N - 1 do Cats[J] := Txt[J];
      Break;
    end;
end;

procedure TChartDrawer.NoData(const AInner: TCsRectF);
const
  Msg = 'データがありません';
var
  F: TCsFontSpec;
begin
  F := Font(10, False);
  F.Color := ClAxis;
  TextTL((AInner.Left + AInner.Right) / 2 - TW(Msg, F) / 2, (AInner.Top + AInner.Bottom) / 2 - LineH(F) / 2, Msg, F);
end;

procedure TChartDrawer.Marker(X, Y, S: Double; AIndex: Integer; AColor: TCsColor);
var
  Pn: TCsPen;
begin
  Pn := CsPen(AColor, 0.75);
  case AIndex mod 4 of
    0: P.Ellipse(CsRectF(X - S, Y - S, X + S, Y + S), Pn, AColor);
    1: P.Polygon([CsPointF(X - S, Y - S), CsPointF(X + S, Y - S), CsPointF(X + S, Y + S), CsPointF(X - S, Y + S)], Pn, AColor);
    2: P.Polygon([CsPointF(X, Y - S * 1.2), CsPointF(X + S * 1.2, Y), CsPointF(X, Y + S * 1.2), CsPointF(X - S * 1.2, Y)], Pn, AColor);
  else
    P.Polygon([CsPointF(X, Y - S * 1.2), CsPointF(X + S * 1.1, Y + S), CsPointF(X - S * 1.1, Y + S)], Pn, AColor);
  end;
end;

procedure TChartDrawer.DrawLegend(var AInner: TCsRectF);
var
  Names: TCsStrArr;
  Cols: array of TCsColor;
  I, N: Integer;
  F: TCsFontSpec;
  MaxW, X, Y, LH, W, Sw: Double;
begin
  if C.Legend = lgNone then Exit;
  F := FLeg;
  { 円・ドーナツは項目、そのほかは系列 }
  Names := nil;
  Cols := nil;
  if C.IsPie then
  begin
    N := NCat;
    SetLength(Names, N);
    SetLength(Cols, N);
    for I := 0 to N - 1 do begin Names[I] := Cats[I]; Cols[I] := CsChartPaletteColor(I); end;
  end
  else
  begin
    N := Length(Ser);
    SetLength(Names, N);
    SetLength(Cols, N);
    for I := 0 to N - 1 do begin Names[I] := Ser[I].Name; Cols[I] := SerColor(I); end;
  end;
  if N = 0 then Exit;
  if (N = 1) and not C.IsPie and (C.Legend in [lgRight, lgLeft, lgTop, lgBottom]) and False then Exit;
  LH := LineH(F) + 3;
  Sw := 10;
  MaxW := 0;
  for I := 0 to N - 1 do MaxW := Max(MaxW, TW(Names[I], F));
  case C.Legend of
    lgRight, lgLeft:
      begin
        W := Min(MaxW, (AInner.Right - AInner.Left) * 0.3) + Sw + 14;
        if C.Legend = lgRight then X := AInner.Right - W else X := AInner.Left;
        Y := (AInner.Top + AInner.Bottom) / 2 - LH * N / 2;
        if Y < AInner.Top then Y := AInner.Top;
        for I := 0 to N - 1 do
        begin
          if Y + LH > AInner.Bottom + 0.5 then Break;
          P.FillRect(CsRectF(X + 4, Y + LH / 2 - Sw / 2 + 1, X + 4 + Sw, Y + LH / 2 + Sw / 2 + 1), Cols[I]);
          TextTL(X + 4 + Sw + 4, Y + 1, Ellipsize(Names[I], F, W - Sw - 14), F);
          Y := Y + LH;
        end;
        if C.Legend = lgRight then AInner.Right := AInner.Right - W - 4 else AInner.Left := AInner.Left + W + 4;
      end;
    lgTop, lgBottom:
      begin
        { 1 行に並べる。入りきらないときは、右を切る }
        W := 0;
        for I := 0 to N - 1 do W := W + Sw + 4 + TW(Names[I], F) + 14;
        X := (AInner.Left + AInner.Right) / 2 - Min(W, AInner.Right - AInner.Left) / 2;
        if C.Legend = lgTop then Y := AInner.Top else Y := AInner.Bottom - LH;
        P.PushClip(CsRectF(AInner.Left, Y, AInner.Right, Y + LH));
        try
          for I := 0 to N - 1 do
          begin
            P.FillRect(CsRectF(X, Y + LH / 2 - Sw / 2 + 1, X + Sw, Y + LH / 2 + Sw / 2 + 1), Cols[I]);
            TextTL(X + Sw + 4, Y + 1, Names[I], F);
            X := X + Sw + 4 + TW(Names[I], F) + 14;
          end;
        finally
          P.PopClip;
        end;
        if C.Legend = lgTop then AInner.Top := AInner.Top + LH + 4 else AInner.Bottom := AInner.Bottom - LH - 4;
      end;
  end;
end;

procedure TChartDrawer.DrawPie(const AInner: TCsRectF);
var
  S: TSerData;
  I, N: Integer;
  Sum, Cum, Sw, Cx, Cy, Rad, Mid, Frac, A: Double;
  Rc: TCsRectF;
  Pn: TCsPen;
  F: TCsFontSpec;
  T: string;
  Tx, Ty: Double;
begin
  if (Length(Ser) = 0) or (Length(Ser[0].V) = 0) then begin NoData(AInner); Exit; end;
  S := Ser[0];
  N := Length(S.V);
  Sum := 0;
  for I := 0 to N - 1 do
    if not IsNaN(S.V[I]) and (S.V[I] > 0) then Sum := Sum + S.V[I];
  if Sum <= 0 then begin NoData(AInner); Exit; end;
  Rad := Min(AInner.Right - AInner.Left, AInner.Bottom - AInner.Top) / 2 - 6;
  if Rad < 8 then Exit;
  Cx := (AInner.Left + AInner.Right) / 2;
  Cy := (AInner.Top + AInner.Bottom) / 2;
  Rc := CsRectF(Cx - Rad, Cy - Rad, Cx + Rad, Cy + Rad);
  Pn := CsPen(ClWhite, 1);
  Cum := 0;
  F := FAxis;
  for I := 0 to N - 1 do
  begin
    if IsNaN(S.V[I]) or (S.V[I] <= 0) then Continue;
    Frac := S.V[I] / Sum;
    Sw := Frac * 360;
    { 12 時の向きから時計回り。描く先の角度は、3 時が 0 で反時計回り }
    if Frac >= 0.9999 then P.Ellipse(Rc, Pn, CsChartPaletteColor(I))
    else P.Pie(Rc, 90 - Cum * 360 - Sw, Sw, Pn, CsChartPaletteColor(I));
    Cum := Cum + Frac;
  end;
  if C.ChartType = ctDoughnut then
    P.Ellipse(CsRectF(Cx - Rad * 0.5, Cy - Rad * 0.5, Cx + Rad * 0.5, Cy + Rad * 0.5), Pn, ClWhite);
  if C.DataLabels then
  begin
    Cum := 0;
    for I := 0 to N - 1 do
    begin
      if IsNaN(S.V[I]) or (S.V[I] <= 0) then Continue;
      Frac := S.V[I] / Sum;
      Mid := (Cum + Frac / 2) * 2 * Pi;                      // 12 時から時計回りのラジアン
      if C.ChartType = ctDoughnut then A := Rad * 0.75 else A := Rad * 0.65;
      Tx := Cx + Sin(Mid) * A;
      Ty := Cy - Cos(Mid) * A;
      T := IntToStr(Round(Frac * 100)) + '%';
      F.Color := ClWhite;
      F.Bold := True;
      TextTL(Tx - TW(T, F) / 2, Ty - LineH(F) / 2, T, F);
      Cum := Cum + Frac;
    end;
  end;
end;

procedure TChartDrawer.DrawCartesian(const AInner: TCsRectF);
var
  Horz, Stacked, Percent, Bars, IsLine, IsArea, Scat: Boolean;
  I, J, K, NS: Integer;
  Lo, Hi, Step, VMin, VMax, XLo, XHi, XStep, XMin, XMax, V, Pos, Pos0: Double;
  PosS, NegS: array of Double;
  Fmt, T: string;
  FA: TCsFontSpec;
  LM, BM, TM, RM, LH, MaxLW, BandW, BarW, Gap, GroupW, X0, Y0, X1, Y1, PrevX, PrevY, Tx, Ty, Frac: Double;
  Ticks: array of Double;
  XTicks: array of Double;
  Stride, NT: Integer;
  AxisPen, GridPen: TCsPen;
  Rc: TCsRectF;
  Started: Boolean;
  Pts: array of TCsPointF;
  Cum: array of Double;
  CatLabelW: Double;
  ZeroPos: Double;
  Sum_: Double;
  FL: TCsFontSpec;

  function ValPos(AV: Double): Double;                    // 値の軸の画面位置（縦棒は y、横棒は x）
  begin
    if Horz then Result := Plot.Left + (AV - Lo) / (Hi - Lo) * (Plot.Right - Plot.Left)
    else Result := Plot.Bottom - (AV - Lo) / (Hi - Lo) * (Plot.Bottom - Plot.Top);
  end;

  function XPos(AV: Double): Double;                      // 散布図の X
  begin
    Result := Plot.Left + (AV - XLo) / (XHi - XLo) * (Plot.Right - Plot.Left);
  end;

  function CatCenter(AI: Integer): Double;                // 項目の中心（縦棒・折れ線は x、横棒は y）
  begin
    if Horz then Result := Plot.Bottom - (AI + 0.5) * BandW
    else Result := Plot.Left + (AI + 0.5) * BandW;
  end;

begin
  Horz := C.IsHorizontal;
  Stacked := C.ChartType in [ctColStacked, ctBarStacked];
  Percent := C.ChartType in [ctColPercent, ctBarPercent];
  Bars := C.ChartType in [ctColClustered, ctColStacked, ctColPercent, ctBarClustered, ctBarStacked, ctBarPercent];
  IsLine := C.ChartType in [ctLine, ctLineMarker];
  IsArea := C.ChartType = ctArea;
  Scat := C.IsScatter;
  NS := Length(Ser);
  if (NS = 0) or (NCat = 0) then begin NoData(AInner); Exit; end;
  FA := FAxis;
  LH := LineH(FA);

  { ---- 値の範囲 ---- }
  VMin := 0;
  VMax := 0;
  if Percent then
  begin
    VMin := 0;
    VMax := 1;
  end
  else if Stacked then
  begin
    SetLength(PosS, NCat);
    SetLength(NegS, NCat);
    for J := 0 to NCat - 1 do
      for I := 0 to NS - 1 do
        if (J < Length(Ser[I].V)) and not IsNaN(Ser[I].V[J]) then
          if Ser[I].V[J] >= 0 then PosS[J] := PosS[J] + Ser[I].V[J] else NegS[J] := NegS[J] + Ser[I].V[J];
    for J := 0 to NCat - 1 do begin VMax := Max(VMax, PosS[J]); VMin := Min(VMin, NegS[J]); end;
  end
  else
  begin
    Started := False;
    for I := 0 to NS - 1 do
      for J := 0 to High(Ser[I].V) do
        if not IsNaN(Ser[I].V[J]) then
          if not Started then begin VMin := Ser[I].V[J]; VMax := VMin; Started := True; end
          else begin VMin := Min(VMin, Ser[I].V[J]); VMax := Max(VMax, Ser[I].V[J]); end;
    if not Started then begin NoData(AInner); Exit; end;
    { 棒と面は 0 を含める。折れ線・散布図は、0 から遠い値なら含めない }
    if Bars or IsArea then
    begin
      VMin := Min(VMin, 0);
      VMax := Max(VMax, 0);
    end
    else if not Scat then
    begin
      if (VMin >= 0) and (VMin > VMax * 5 / 6) then else VMin := Min(VMin, 0);
      if (VMax <= 0) and (VMax < VMin * 5 / 6) then else VMax := Max(VMax, 0);
    end;
  end;
  NiceAxis(VMin, VMax, not C.ValMinAuto, not C.ValMaxAuto, C.ValMin, C.ValMax, C.ValMajor, Lo, Hi, Step);
  if Percent then
  begin
    if C.ValMajor <= 0 then Step := 0.2;
    if C.ValMinAuto then Lo := 0;
    if C.ValMaxAuto then Hi := 1;
  end;
  if Percent and (C.ValFormat = '') then Fmt := '0%' else Fmt := C.ValFormat;

  { 値の軸の目盛り }
  Ticks := nil;
  NT := Max(1, Round((Hi - Lo) / Step + 1E-6));
  SetLength(Ticks, NT + 1);
  for I := 0 to NT do Ticks[I] := Lo + I * Step;

  { 散布図の X の軸 }
  XLo := 0; XHi := 1; XStep := 1;
  if Scat then
  begin
    Started := False;
    XMin := 0; XMax := 0;
    for I := 0 to NS - 1 do
      for J := 0 to High(Ser[I].X) do
        if not IsNaN(Ser[I].X[J]) then
          if not Started then begin XMin := Ser[I].X[J]; XMax := XMin; Started := True; end
          else begin XMin := Min(XMin, Ser[I].X[J]); XMax := Max(XMax, Ser[I].X[J]); end;
    NiceAxis(XMin, XMax, False, False, 0, 0, 0, XLo, XHi, XStep);
    SetLength(XTicks, Max(1, Round((XHi - XLo) / XStep + 1E-6)) + 1);
    for I := 0 to High(XTicks) do XTicks[I] := XLo + I * XStep;
  end;

  { ---- 余白（軸の文字・軸の題） ---- }
  MaxLW := 0;
  if Horz then
  begin
    for J := 0 to NCat - 1 do MaxLW := Max(MaxLW, TW(Cats[J], FA));
    MaxLW := Min(MaxLW, (AInner.Right - AInner.Left) * 0.3);
  end
  else
    for I := 0 to High(Ticks) do MaxLW := Max(MaxLW, TW(TickText(Book, Ticks[I], Step, Fmt), FA));
  if Scat then
  begin
    MaxLW := 0;
    for I := 0 to High(Ticks) do MaxLW := Max(MaxLW, TW(TickText(Book, Ticks[I], Step, Fmt), FA));
  end;
  LM := MaxLW + 8;
  RM := 8;
  BM := LH + 6;
  TM := 4;
  { 縦の軸の題は、軸の上に横書き。下の題は、軸の文字の下 }
  if Horz then
  begin
    if C.CatTitle <> '' then TM := TM + LH + 2;
    if C.ValTitle <> '' then BM := BM + LH + 2;
  end
  else
  begin
    if C.ValTitle <> '' then TM := TM + LH + 2;
    if C.CatTitle <> '' then BM := BM + LH + 2;
  end;
  Plot := CsRectF(AInner.Left + LM, AInner.Top + TM + LH / 2, AInner.Right - RM, AInner.Bottom - BM);
  if (Plot.Right - Plot.Left < 20) or (Plot.Bottom - Plot.Top < 20) then Exit;

  AxisPen := CsPen(ClAxis, 0.75);
  GridPen := CsPen(ClGrid, 0.5);

  { ---- 目盛り線と値の文字 ---- }
  for I := 0 to High(Ticks) do
  begin
    Pos := ValPos(Ticks[I]);
    T := TickText(Book, Ticks[I], Step, Fmt);
    if Horz then
    begin
      if C.GridLines then P.Line(Pos, Plot.Top, Pos, Plot.Bottom, GridPen);
      TextTL(Pos - TW(T, FA) / 2, Plot.Bottom + 4, T, FA);
    end
    else
    begin
      if C.GridLines then P.Line(Plot.Left, Pos, Plot.Right, Pos, GridPen);
      TextTL(Plot.Left - 6 - TW(T, FA), Pos - LH / 2, T, FA);
    end;
  end;
  if Scat then
  begin
    for I := 0 to High(XTicks) do
    begin
      Pos := XPos(XTicks[I]);
      T := TickText(Book, XTicks[I], XStep, '');
      if C.GridLines and (I > 0) and (I < High(XTicks)) then P.Line(Pos, Plot.Top, Pos, Plot.Bottom, GridPen);
      TextTL(Pos - TW(T, FA) / 2, Plot.Bottom + 4, T, FA);
    end;
  end;

  { ---- 項目の軸の文字 ---- }
  if not Scat then
  begin
    if Horz then BandW := (Plot.Bottom - Plot.Top) / NCat else BandW := (Plot.Right - Plot.Left) / NCat;
    CatLabelW := 0;
    for J := 0 to NCat - 1 do CatLabelW := Max(CatLabelW, TW(Cats[J], FA));
    if Horz then Stride := Max(1, Ceil(LH / Max(1, BandW)))
    else Stride := Max(1, Ceil((CatLabelW + 6) / Max(1, BandW)));
    for J := 0 to NCat - 1 do
    begin
      if J mod Stride <> 0 then Continue;
      if Horz then
        TextTL(Plot.Left - 6 - Min(TW(Cats[J], FA), MaxLW), CatCenter(J) - LH / 2, Ellipsize(Cats[J], FA, MaxLW), FA)
      else
      begin
        T := Ellipsize(Cats[J], FA, Max(BandW * Stride - 4, 10));
        TextTL(CatCenter(J) - TW(T, FA) / 2, Plot.Bottom + 4, T, FA);
      end;
    end;
  end;

  { ---- 軸の線（値 0 の位置に、項目の軸） ---- }
  ZeroPos := ValPos(Min(Max(0, Lo), Hi));
  P.PushClip(CsRectF(Plot.Left - 5, Plot.Top - 5, Plot.Right + 5, Plot.Bottom + 5));
  try
    if Scat then
    begin
      P.Line(Plot.Left, Plot.Top, Plot.Left, Plot.Bottom, AxisPen);
      P.Line(Plot.Left, Plot.Bottom, Plot.Right, Plot.Bottom, AxisPen);
    end
    else if Horz then P.Line(ZeroPos, Plot.Top, ZeroPos, Plot.Bottom, AxisPen)
    else P.Line(Plot.Left, ZeroPos, Plot.Right, ZeroPos, AxisPen);

    { ---- 系列 ---- }
    if Bars then
    begin
      Gap := BandW * 0.2;
      GroupW := BandW - Gap;
      if Stacked or Percent then BarW := GroupW else BarW := GroupW / NS;
      Cum := nil;
      SetLength(Cum, NCat);
      for I := 0 to NS - 1 do
        for J := 0 to Min(NCat, Length(Ser[I].V)) - 1 do
        begin
          V := Ser[I].V[J];
          if IsNaN(V) then Continue;
          if Percent then
          begin
            Sum_ := 0;
            for K := 0 to NS - 1 do
              if (J < Length(Ser[K].V)) and not IsNaN(Ser[K].V[J]) then Sum_ := Sum_ + Abs(Ser[K].V[J]);
            if Sum_ > 0 then Frac := V / Sum_ else Frac := 0;
            V := Frac;
          end;
          if Stacked or Percent then
          begin
            Pos0 := ValPos(Cum[J]);
            Cum[J] := Cum[J] + V;
            Pos := ValPos(Cum[J]);
            X0 := CatCenter(J) - GroupW / 2;
            X1 := X0 + GroupW;
          end
          else
          begin
            Pos0 := ZeroPos;
            Pos := ValPos(V);
            X0 := CatCenter(J) - GroupW / 2 + I * BarW;
            X1 := X0 + BarW;
          end;
          if Horz then Rc := CsRectF(Min(Pos0, Pos), X0, Max(Pos0, Pos), X1)
          else Rc := CsRectF(X0, Min(Pos0, Pos), X1, Max(Pos0, Pos));
          Rc.Left := Rc.Left;
          P.Polygon([CsPointF(Rc.Left, Rc.Top), CsPointF(Rc.Right, Rc.Top), CsPointF(Rc.Right, Rc.Bottom), CsPointF(Rc.Left, Rc.Bottom)],
            CsPen(ClWhite, 0.5), SerColor(I));
          if C.DataLabels then
          begin
            if Percent then T := IntToStr(Round(V * 100)) + '%' else T := LabelText(Ser[I].V[J]);
            if Stacked or Percent then
            begin
              Tx := (Rc.Left + Rc.Right) / 2 - TW(T, FA) / 2;
              Ty := (Rc.Top + Rc.Bottom) / 2 - LH / 2;
              if ((Rc.Bottom - Rc.Top >= LH) or Horz) and ((Rc.Right - Rc.Left >= TW(T, FA)) or not Horz) then
              begin
                FL := FA;
                FL.Color := ClWhite;
                TextTL(Tx, Ty, T, FL);
              end;
            end
            else if Horz then
              TextTL(Max(Rc.Right, Rc.Left) + 3, (Rc.Top + Rc.Bottom) / 2 - LH / 2, T, FA)
            else if V >= 0 then
              TextTL((Rc.Left + Rc.Right) / 2 - TW(T, FA) / 2, Rc.Top - LH - 1, T, FA)
            else
              TextTL((Rc.Left + Rc.Right) / 2 - TW(T, FA) / 2, Rc.Bottom + 1, T, FA);
          end;
        end;
    end
    else if IsArea then
    begin
      for I := NS - 1 downto 0 do
      begin
        Pts := nil;
        SetLength(Pts, 0);
        for J := 0 to Min(NCat, Length(Ser[I].V)) - 1 do
        begin
          if IsNaN(Ser[I].V[J]) then Continue;
          SetLength(Pts, Length(Pts) + 1);
          Pts[High(Pts)] := CsPointF(CatCenter(J), ValPos(Ser[I].V[J]));
        end;
        if Length(Pts) < 2 then Continue;
        SetLength(Pts, Length(Pts) + 2);
        Pts[High(Pts) - 1] := CsPointF(Pts[High(Pts) - 2].X, ZeroPos);
        Pts[High(Pts)] := CsPointF(Pts[0].X, ZeroPos);
        P.Polygon(Pts, CsPen(SerColor(I), 1), SerColor(I));
      end;
      if C.DataLabels then
        for I := 0 to NS - 1 do
          for J := 0 to Min(NCat, Length(Ser[I].V)) - 1 do
            if not IsNaN(Ser[I].V[J]) then
            begin
              T := LabelText(Ser[I].V[J]);
              TextTL(CatCenter(J) - TW(T, FA) / 2, ValPos(Ser[I].V[J]) - LH - 2, T, FA);
            end;
    end
    else if IsLine or Scat then
    begin
      for I := 0 to NS - 1 do
      begin
        Started := False;
        PrevX := 0; PrevY := 0;
        for J := 0 to Length(Ser[I].V) - 1 do
        begin
          if IsNaN(Ser[I].V[J]) then begin Started := False; Continue; end;
          if Scat then
          begin
            if (J >= Length(Ser[I].X)) or IsNaN(Ser[I].X[J]) then begin Started := False; Continue; end;
            X0 := XPos(Ser[I].X[J]);
          end
          else if J >= NCat then Break
          else X0 := CatCenter(J);
          Y0 := ValPos(Ser[I].V[J]);
          if (IsLine or (C.ChartType = ctScatterLine)) and Started then
            P.Line(PrevX, PrevY, X0, Y0, CsPen(SerColor(I), 2));
          PrevX := X0; PrevY := Y0; Started := True;
        end;
        { 印 }
        if (C.ChartType in [ctLineMarker, ctScatter, ctScatterLine]) or C.DataLabels then
          for J := 0 to Length(Ser[I].V) - 1 do
          begin
            if IsNaN(Ser[I].V[J]) then Continue;
            if Scat then
            begin
              if (J >= Length(Ser[I].X)) or IsNaN(Ser[I].X[J]) then Continue;
              X0 := XPos(Ser[I].X[J]);
            end
            else if J >= NCat then Break
            else X0 := CatCenter(J);
            Y0 := ValPos(Ser[I].V[J]);
            if C.ChartType in [ctLineMarker, ctScatter, ctScatterLine] then Marker(X0, Y0, 3.2, I, SerColor(I));
            if C.DataLabels then
            begin
              T := LabelText(Ser[I].V[J]);
              TextTL(X0 - TW(T, FA) / 2, Y0 - LH - 4, T, FA);
            end;
          end;
      end;
    end;
  finally
    P.PopClip;
  end;

  { ---- 軸の題 ---- }
  if Horz then
  begin
    TextTL(AInner.Left + 2, AInner.Top, C.CatTitle, FA);
    if C.ValTitle <> '' then TextTL((Plot.Left + Plot.Right) / 2 - TW(C.ValTitle, FA) / 2, AInner.Bottom - LH - 1, C.ValTitle, FA);
  end
  else
  begin
    TextTL(AInner.Left + 2, AInner.Top, C.ValTitle, FA);
    if C.CatTitle <> '' then TextTL((Plot.Left + Plot.Right) / 2 - TW(C.CatTitle, FA) / 2, AInner.Bottom - LH - 1, C.CatTitle, FA);
  end;
  { 外枠の軸の線（下と左）。散布図以外は、項目の軸を 0 の所に引いたので、外側の枠は引かない }
  if not Scat then
  begin
    if Horz then P.Line(Plot.Left, Plot.Bottom, Plot.Right, Plot.Bottom, GridPen)
    else P.Line(Plot.Left, Plot.Top, Plot.Left, Plot.Bottom, GridPen);
  end;
end;

procedure TChartDrawer.Run;
var
  Inner: TCsRectF;
  Pn: TCsPen;
  Y: Double;
begin
  { 背景と枠 }
  Pn := CsPen(ClGrid, 0.75);
  P.Polygon([CsPointF(R.Left, R.Top), CsPointF(R.Right, R.Top), CsPointF(R.Right, R.Bottom), CsPointF(R.Left, R.Bottom)], Pn, ClWhite);
  FTitle := Font(13, True);
  FAxis := Font(9, False);
  FLeg := Font(9, False);
  Gather;
  Inner := CsRectF(R.Left + 8, R.Top + 6, R.Right - 8, R.Bottom - 6);
  if (Inner.Right - Inner.Left < 40) or (Inner.Bottom - Inner.Top < 40) then Exit;
  P.PushClip(R);
  try
    if C.Title <> '' then
    begin
      Y := Inner.Top;
      TextTL((Inner.Left + Inner.Right) / 2 - Min(TW(C.Title, FTitle), Inner.Right - Inner.Left) / 2, Y,
        Ellipsize(C.Title, FTitle, Inner.Right - Inner.Left), FTitle);
      Inner.Top := Inner.Top + LineH(FTitle) + 6;
    end;
    DrawLegend(Inner);
    if C.IsPie then DrawPie(Inner) else DrawCartesian(Inner);
  finally
    P.PopClip;
  end;
end;

procedure TCsChart.Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook);
var
  D: TChartDrawer;
begin
  D := TChartDrawer.Create(P, Self, ABook, R);
  try
    D.Run;
  finally
    D.Free;
  end;
end;

{ ---------- xlsx ---------- }

const
  NsC = 'http://schemas.openxmlformats.org/drawingml/2006/chart';
  NsR = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  AxCat = '111111';
  AxVal = '222222';

function Hex6(AColor: TCsColor): string;
begin
  Result := IntToHex(AColor and $FF, 2) + IntToHex((AColor shr 8) and $FF, 2) + IntToHex((AColor shr 16) and $FF, 2);
end;

function SolidXml(AColor: TCsColor): string;
begin
  Result := '<a:solidFill><a:srgbClr val="' + Hex6(AColor) + '"/></a:solidFill>';
end;

function RichXml(const AText: string; ASize: Integer; ABold: Boolean): string;
begin
  Result := '<c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz="' + IntToStr(ASize) + '" b="' + IntToStr(Ord(ABold)) +
    '"/></a:pPr><a:r><a:rPr lang="ja-JP" sz="' + IntToStr(ASize) + '" b="' + IntToStr(Ord(ABold)) + '"/><a:t>' + CsXmlEsc(AText) +
    '</a:t></a:r></a:p></c:rich></c:tx>';
end;

function TitleXml(const AText: string; ASize: Integer; ABold: Boolean): string;
begin
  if AText = '' then Result := ''
  else Result := '<c:title>' + RichXml(AText, ASize, ABold) + '<c:overlay val="0"/></c:title>';
end;

function SerXml(C: TCsChart; AIdx: Integer): string;
var
  S: TCsChartSeries;
  Col: TCsColor;
  Fill: string;
  I: Integer;
begin
  S := C.Series[AIdx];
  if S.Color <> CsClNone then Col := S.Color else Col := CsChartPaletteColor(AIdx);
  Fill := SolidXml(Col);
  Result := '<c:ser><c:idx val="' + IntToStr(AIdx) + '"/><c:order val="' + IntToStr(AIdx) + '"/>';
  if S.NameRef <> '' then Result := Result + '<c:tx><c:strRef><c:f>' + CsXmlEsc(S.NameRef) + '</c:f></c:strRef></c:tx>'
  else if S.Name <> '' then Result := Result + '<c:tx><c:v>' + CsXmlEsc(S.Name) + '</c:v></c:tx>';
  case C.ChartType of
    ctLine, ctLineMarker:
      begin
        Result := Result + '<c:spPr><a:ln w="28575" cap="rnd">' + Fill + '<a:round/></a:ln></c:spPr>';
        if C.ChartType = ctLineMarker then
          Result := Result + '<c:marker><c:symbol val="circle"/><c:size val="6"/><c:spPr>' + Fill + '</c:spPr></c:marker>'
        else Result := Result + '<c:marker><c:symbol val="none"/></c:marker>';
      end;
    ctScatter, ctScatterLine:
      begin
        if C.ChartType = ctScatter then Result := Result + '<c:spPr><a:ln w="19050"><a:noFill/></a:ln></c:spPr>'
        else Result := Result + '<c:spPr><a:ln w="19050" cap="rnd">' + Fill + '<a:round/></a:ln></c:spPr>';
        Result := Result + '<c:marker><c:symbol val="circle"/><c:size val="6"/><c:spPr>' + Fill + '</c:spPr></c:marker>';
      end;
    ctPie, ctDoughnut:
      begin
        Result := Result + '<c:spPr>' + Fill + '</c:spPr>';
        for I := 0 to 11 do
          Result := Result + '<c:dPt><c:idx val="' + IntToStr(I) + '"/><c:bubble3D val="0"/><c:spPr>' + SolidXml(CsChartPaletteColor(I)) +
            '</c:spPr></c:dPt>';
      end;
    ctArea: Result := Result + '<c:spPr>' + Fill + '</c:spPr>';
  else
    Result := Result + '<c:spPr>' + Fill + '</c:spPr><c:invertIfNegative val="0"/>';
  end;
  if C.IsScatter then
  begin
    if S.XRef <> '' then Result := Result + '<c:xVal><c:numRef><c:f>' + CsXmlEsc(S.XRef) + '</c:f></c:numRef></c:xVal>';
    if S.ValRef <> '' then Result := Result + '<c:yVal><c:numRef><c:f>' + CsXmlEsc(S.ValRef) + '</c:f></c:numRef></c:yVal>';
    Result := Result + '<c:smooth val="0"/>';
  end
  else
  begin
    if S.CatRef <> '' then Result := Result + '<c:cat><c:strRef><c:f>' + CsXmlEsc(S.CatRef) + '</c:f></c:strRef></c:cat>';
    if S.ValRef <> '' then Result := Result + '<c:val><c:numRef><c:f>' + CsXmlEsc(S.ValRef) + '</c:f></c:numRef></c:val>';
    if C.ChartType in [ctLine, ctLineMarker] then Result := Result + '<c:smooth val="0"/>';
  end;
  Result := Result + '</c:ser>';
end;

function DLblsXml(C: TCsChart): string;
begin
  if not C.DataLabels then Exit('');
  Result := '<c:dLbls><c:showLegendKey val="0"/><c:showVal val="' + IntToStr(Ord(not C.IsPie)) + '"/><c:showCatName val="0"/>' +
    '<c:showSerName val="0"/><c:showPercent val="' + IntToStr(Ord(C.IsPie)) + '"/><c:showBubbleSize val="0"/></c:dLbls>';
end;

function ScalingXml(C: TCsChart; AValue: Boolean): string;
begin
  Result := '<c:scaling><c:orientation val="minMax"/>';
  if AValue then
  begin
    if not C.ValMaxAuto then Result := Result + '<c:max val="' + DblText(C.ValMax) + '"/>';
    if not C.ValMinAuto then Result := Result + '<c:min val="' + DblText(C.ValMin) + '"/>';
  end;
  Result := Result + '</c:scaling>';
end;

function ChartPartXml(C: TCsChart): string;
const
  LegPos: array[TCsLegendPos] of string = ('r', 't', 'b', 'l', 'r');
var
  Sers, Grp, Axes, Fmt, ValPos, CatPos, Unit_: string;
  I: Integer;
  Pct: Boolean;
begin
  Sers := '';
  for I := 0 to High(C.Series) do Sers := Sers + SerXml(C, I);
  Pct := C.ChartType in [ctColPercent, ctBarPercent];
  Axes := '';
  case C.ChartType of
    ctColClustered, ctColStacked, ctColPercent, ctBarClustered, ctBarStacked, ctBarPercent:
      begin
        Grp := '<c:barChart><c:barDir val="' + IfThen(C.IsHorizontal, 'bar', 'col') + '"/><c:grouping val="';
        if C.ChartType in [ctColClustered, ctBarClustered] then Grp := Grp + 'clustered'
        else if Pct then Grp := Grp + 'percentStacked' else Grp := Grp + 'stacked';
        Grp := Grp + '"/><c:varyColors val="0"/>' + Sers + DLblsXml(C) + '<c:gapWidth val="150"/>';
        if not (C.ChartType in [ctColClustered, ctBarClustered]) then Grp := Grp + '<c:overlap val="100"/>';
        Grp := Grp + '<c:axId val="' + AxCat + '"/><c:axId val="' + AxVal + '"/></c:barChart>';
      end;
    ctLine, ctLineMarker:
      Grp := '<c:lineChart><c:grouping val="standard"/><c:varyColors val="0"/>' + Sers + DLblsXml(C) +
        '<c:marker val="1"/><c:axId val="' + AxCat + '"/><c:axId val="' + AxVal + '"/></c:lineChart>';
    ctArea:
      Grp := '<c:areaChart><c:grouping val="standard"/><c:varyColors val="0"/>' + Sers + DLblsXml(C) +
        '<c:axId val="' + AxCat + '"/><c:axId val="' + AxVal + '"/></c:areaChart>';
    ctPie:
      Grp := '<c:pieChart><c:varyColors val="1"/>' + Sers + DLblsXml(C) + '<c:firstSliceAng val="0"/></c:pieChart>';
    ctDoughnut:
      Grp := '<c:doughnutChart><c:varyColors val="1"/>' + Sers + DLblsXml(C) + '<c:firstSliceAng val="0"/><c:holeSize val="50"/></c:doughnutChart>';
  else
    Grp := '<c:scatterChart><c:scatterStyle val="lineMarker"/><c:varyColors val="0"/>' + Sers + DLblsXml(C) +
      '<c:axId val="' + AxCat + '"/><c:axId val="' + AxVal + '"/></c:scatterChart>';
  end;
  if not C.IsPie then
  begin
    if C.IsHorizontal then begin CatPos := 'l'; ValPos := 'b'; end else begin CatPos := 'b'; ValPos := 'l'; end;
    if Pct and (C.ValFormat = '') then Fmt := '<c:numFmt formatCode="0%" sourceLinked="0"/>'
    else if C.ValFormat <> '' then Fmt := '<c:numFmt formatCode="' + CsXmlEsc(C.ValFormat) + '" sourceLinked="0"/>'
    else Fmt := '<c:numFmt formatCode="General" sourceLinked="1"/>';
    Unit_ := '';
    if C.ValMajor > 0 then Unit_ := '<c:majorUnit val="' + DblText(C.ValMajor) + '"/>';
    if C.IsScatter then
      Axes := '<c:valAx><c:axId val="' + AxCat + '"/>' + ScalingXml(C, False) + '<c:delete val="0"/><c:axPos val="b"/>' +
        TitleXml(C.CatTitle, 1000, False) + '<c:numFmt formatCode="General" sourceLinked="1"/><c:majorTickMark val="out"/>' +
        '<c:minorTickMark val="none"/><c:tickLblPos val="nextTo"/><c:crossAx val="' + AxVal + '"/><c:crosses val="autoZero"/>' +
        '<c:crossBetween val="midCat"/></c:valAx>'
    else
      Axes := '<c:catAx><c:axId val="' + AxCat + '"/>' + ScalingXml(C, False) + '<c:delete val="0"/><c:axPos val="' + CatPos + '"/>' +
        TitleXml(C.CatTitle, 1000, False) + '<c:numFmt formatCode="General" sourceLinked="1"/><c:majorTickMark val="out"/>' +
        '<c:minorTickMark val="none"/><c:tickLblPos val="nextTo"/><c:crossAx val="' + AxVal + '"/><c:crosses val="autoZero"/>' +
        '<c:auto val="1"/><c:lblAlgn val="ctr"/><c:lblOffset val="100"/><c:noMultiLvlLbl val="0"/></c:catAx>';
    Axes := Axes + '<c:valAx><c:axId val="' + AxVal + '"/>' + ScalingXml(C, True) + '<c:delete val="0"/><c:axPos val="' + ValPos + '"/>';
    if C.GridLines then Axes := Axes + '<c:majorGridlines/>';
    Axes := Axes + TitleXml(C.ValTitle, 1000, False) + Fmt + '<c:majorTickMark val="out"/><c:minorTickMark val="none"/>' +
      '<c:tickLblPos val="nextTo"/><c:crossAx val="' + AxCat + '"/><c:crosses val="autoZero"/><c:crossBetween val="' +
      IfThen(C.IsScatter or (C.ChartType = ctArea), 'midCat', 'between') + '"/>' + Unit_ + '</c:valAx>';
  end;
  Result := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding + '<c:chartSpace xmlns:c="' + NsC +
    '" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="' + NsR + '"><c:roundedCorners val="0"/><c:chart>' +
    TitleXml(C.Title, 1400, True) + '<c:autoTitleDeleted val="' + IntToStr(Ord(C.Title = '')) + '"/><c:plotArea><c:layout/>' +
    Grp + Axes + '</c:plotArea>';
  if C.Legend <> lgNone then Result := Result + '<c:legend><c:legendPos val="' + LegPos[C.Legend] + '"/><c:overlay val="0"/></c:legend>';
  Result := Result + '<c:plotVisOnly val="1"/><c:dispBlanksAs val="gap"/></c:chart>';
  if C.FontName <> '' then
    Result := Result + '<c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr><a:latin typeface="' + CsXmlEsc(C.FontName) +
      '"/><a:ea typeface="' + CsXmlEsc(C.FontName) + '"/></a:defRPr></a:pPr><a:endParaRPr lang="en-US"/></a:p></c:txPr>';
  Result := Result + '</c:chartSpace>';
end;

function CsChartXlsxWrite(AObj: TCsObj; ACtx: TCsXlsxPartWriter): string;
var
  C: TCsChart;
  Part, RId, Name: string;
  Id: Integer;
begin
  Result := '';
  if not (AObj is TCsChart) then Exit;
  C := TCsChart(AObj);
  Part := 'xl/charts/chart' + IntToStr(ACtx.NextNo('chart')) + '.xml';
  RId := ACtx.AddPart(Part, 'application/vnd.openxmlformats-officedocument.drawingml.chart+xml',
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/chart', ChartPartXml(C));
  Name := C.Name;
  Id := ACtx.ShapeId;
  if Name = '' then Name := 'Chart ' + IntToStr(Id);
  Result := CsXlsxAnchorBegin(C) + '<xdr:graphicFrame macro=""><xdr:nvGraphicFramePr><xdr:cNvPr id="' + IntToStr(Id) +
    '" name="' + CsXmlEsc(Name) + '"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x="0" y="0"/>' +
    '<a:ext cx="0" cy="0"/></xdr:xfrm><a:graphic><a:graphicData uri="' + NsC + '"><c:chart xmlns:c="' + NsC + '" xmlns:r="' + NsR +
    '" r:id="' + RId + '"/></a:graphicData></a:graphic></xdr:graphicFrame>' + CsXlsxAnchorEnd;
end;

{ ---- 読む ---- }

function ElemText(AElem: TDOMNode): string;
begin
  Result := '';
  if AElem <> nil then Result := Trim(UTF16ToUTF8(AElem.TextContent));
end;

function RefOf(AParent: TDOMNode): string;                 // c:strRef / c:numRef の c:f
var
  E: TDOMElement;
begin
  Result := '';
  if AParent = nil then Exit;
  E := CsXmlChild(AParent, 'numRef');
  if E = nil then E := CsXmlChild(AParent, 'strRef');
  if E = nil then Exit;
  Result := ElemText(CsXmlChild(E, 'f'));
  if (Result <> '') and (Result[1] = '=') then Delete(Result, 1, 1);
end;

function ReadSrgb(AParent: TDOMNode; out AColor: TCsColor): Boolean;      // 親の直下の solidFill/srgbClr
var
  Sf, Cl: TDOMElement;
  V: string;
  N: Integer;
begin
  Result := False;
  Sf := CsXmlChild(AParent, 'solidFill');
  if Sf = nil then Exit;
  Cl := CsXmlChild(Sf, 'srgbClr');
  V := CsXmlAttr(Cl, 'val');
  if Length(V) <> 6 then Exit;
  N := StrToIntDef('$' + V, -1);
  if N < 0 then Exit;
  AColor := TCsColor(((N shr 16) and $FF) or (N and $FF00) or ((N and $FF) shl 16));
  Result := True;
end;

function CsChartXlsxRead(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
var
  Gf, Gd, Ce, Cs, Ch, Pa, Grp, N, X, Ax: TDOMElement;
  Node: TDOMNode;
  Doc: TXMLDocument;
  RId, Part, V, GName, PosV: string;
  C: TCsChart;
  Groups: Integer;
  Col: TCsColor;
  AnyLine, AnyNoLine, Labels, Pct: Boolean;

  procedure Skip(const AItem: string);
  begin
    if ACtx <> nil then ACtx.Skipped(AItem);
  end;

  procedure ReadSeries(ASer: TDOMElement);
  var
    S: TCsChartSeries;
    T: TDOMElement;
    K: Integer;
  begin
    S.Name := '';
    S.NameRef := '';
    S.CatRef := '';
    S.ValRef := '';
    S.XRef := '';
    S.Color := CsClNone;
    T := CsXmlChild(ASer, 'tx');
    if T <> nil then
    begin
      S.NameRef := RefOf(T);
      if S.NameRef = '' then S.Name := ElemText(CsXmlChild(T, 'v'));
    end;
    if C.IsScatter then
    begin
      S.XRef := RefOf(CsXmlChild(ASer, 'xVal'));
      S.ValRef := RefOf(CsXmlChild(ASer, 'yVal'));
    end
    else
    begin
      S.CatRef := RefOf(CsXmlChild(ASer, 'cat'));
      S.ValRef := RefOf(CsXmlChild(ASer, 'val'));
    end;
    T := CsXmlChild(ASer, 'spPr');
    Col := CsClNone;
    if T <> nil then
    begin
      if (CsXmlChild(CsXmlChild(T, 'solidFill'), 'schemeClr') <> nil) or (CsXmlChild(CsXmlChild(CsXmlChild(T, 'ln'), 'solidFill'), 'schemeClr') <> nil) then
        Skip('グラフのテーマの色（並びの色にした）');
      if not ReadSrgb(T, Col) then
        if CsXmlChild(T, 'ln') <> nil then
          if not ReadSrgb(CsXmlChild(T, 'ln'), Col) then Col := CsClNone;
      if (CsXmlChild(T, 'ln') <> nil) and (CsXmlChild(CsXmlChild(T, 'ln'), 'noFill') <> nil) then AnyNoLine := True else AnyLine := True;
      if (CsXmlChild(T, 'solidFill') <> nil) or (CsXmlChild(T, 'ln') <> nil) then S.Color := Col;
      { 並びの色と同じなら、自動のまま }
      K := Length(C.Series);
      if (S.Color <> CsClNone) and (S.Color = CsChartPaletteColor(K)) then S.Color := CsClNone;
    end
    else AnyLine := True;
    if (S.ValRef = '') and ((CsXmlChild(ASer, 'val') <> nil) or (CsXmlChild(ASer, 'yVal') <> nil)) then
      Skip('グラフの値（セルの参照でないもの）');
    if CsXmlChild(ASer, 'trendline') <> nil then Skip('グラフの近似曲線');
    if CsXmlChild(ASer, 'errBars') <> nil then Skip('グラフの誤差範囲');
    K := Length(C.Series);
    SetLength(C.Series, K + 1);
    C.Series[K] := S;
    if CsXmlChild(ASer, 'dLbls') <> nil then
      if ElemText(CsXmlChild(CsXmlChild(ASer, 'dLbls'), 'showVal')) = '' then
        if CsXmlAttr(CsXmlChild(CsXmlChild(ASer, 'dLbls'), 'showVal'), 'val', '0') = '1' then Labels := True;
  end;

  function AxisPos(AAx: TDOMElement): string;
  begin
    Result := CsXmlAttr(CsXmlChild(AAx, 'axPos'), 'val');
  end;

begin
  Result := nil;
  Gf := CsXmlChild(AAnchor, 'graphicFrame');
  if Gf = nil then Exit;
  Gd := CsXmlChild(CsXmlChild(Gf, 'graphic'), 'graphicData');
  Ce := CsXmlChild(Gd, 'chart');
  if Ce = nil then Exit;
  RId := CsXmlAttr(Ce, 'r:id');
  if (RId = '') or (ACtx = nil) then Exit;
  Part := ACtx.RelTarget(RId);
  if Part = '' then Exit;
  Doc := ACtx.PartDoc(Part);
  if Doc = nil then Exit;
  C := TCsChart.Create;
  try
    try
      Cs := Doc.DocumentElement;
      Ch := CsXmlChild(Cs, 'chart');
      Pa := CsXmlChild(Ch, 'plotArea');
      if Pa = nil then Exit;
      { 種類 }
      Grp := nil;
      Groups := 0;
      Node := Pa.FirstChild;
      while Node <> nil do
      begin
        if Node.NodeType = ELEMENT_NODE then
        begin
          GName := CsXmlLocal(Node);
          if (GName = 'barChart') or (GName = 'lineChart') or (GName = 'areaChart') or (GName = 'pieChart') or
            (GName = 'doughnutChart') or (GName = 'scatterChart') then
          begin
            Inc(Groups);
            if Grp = nil then Grp := TDOMElement(Node);
          end
          else if Pos('Chart', GName) > 0 then
          begin
            { 3D・レーダー・株価・バブルなど：読まない（グラフは捨てて、報告に数える） }
            Exit;
          end;
        end;
        Node := Node.NextSibling;
      end;
      if Grp = nil then Exit;
      if Groups > 1 then Skip('グラフの組み合わせ（最初の種類だけ）');
      GName := CsXmlLocal(Grp);
      V := CsXmlAttr(CsXmlChild(Grp, 'grouping'), 'val', 'clustered');
      Pct := V = 'percentStacked';
      AnyLine := False;
      AnyNoLine := False;
      Labels := False;
      if GName = 'barChart' then
      begin
        if CsXmlAttr(CsXmlChild(Grp, 'barDir'), 'val', 'col') = 'bar' then
        begin
          if Pct then C.ChartType := ctBarPercent else if V = 'stacked' then C.ChartType := ctBarStacked else C.ChartType := ctBarClustered;
        end
        else if Pct then C.ChartType := ctColPercent else if V = 'stacked' then C.ChartType := ctColStacked else C.ChartType := ctColClustered;
      end
      else if GName = 'lineChart' then C.ChartType := ctLine
      else if GName = 'areaChart' then C.ChartType := ctArea
      else if GName = 'pieChart' then C.ChartType := ctPie
      else if GName = 'doughnutChart' then C.ChartType := ctDoughnut
      else C.ChartType := ctScatter;
      if (GName = 'lineChart') or (GName = 'areaChart') then
        if (V = 'stacked') or Pct then Skip('グラフの積み上げ（重ねて表示）');
      { 系列 }
      Node := Grp.FirstChild;
      while Node <> nil do
      begin
        if (Node.NodeType = ELEMENT_NODE) and (CsXmlLocal(Node) = 'ser') then
        begin
          ReadSeries(TDOMElement(Node));
          if (GName = 'lineChart') and (Length(C.Series) = 1) then
          begin
            N := CsXmlChild(TDOMElement(Node), 'marker');
            if (N <> nil) and (CsXmlAttr(CsXmlChild(N, 'symbol'), 'val', 'none') <> 'none') then C.ChartType := ctLineMarker;
          end;
        end
        else if (Node.NodeType = ELEMENT_NODE) and (CsXmlLocal(Node) = 'dLbls') then
        begin
          if CsXmlAttr(CsXmlChild(TDOMElement(Node), 'showVal'), 'val', '0') = '1' then Labels := True;
          if CsXmlAttr(CsXmlChild(TDOMElement(Node), 'showPercent'), 'val', '0') = '1' then Labels := True;
        end;
        Node := Node.NextSibling;
      end;
      if (GName = 'scatterChart') and AnyLine then C.ChartType := ctScatterLine;
      C.DataLabels := Labels;
      { 題・凡例 }
      C.Title := '';
      X := CsXmlChild(Ch, 'title');
      if X <> nil then C.Title := ElemText(CsXmlChild(X, 'tx'));
      C.Legend := lgNone;
      X := CsXmlChild(Ch, 'legend');
      if X <> nil then
      begin
        V := CsXmlAttr(CsXmlChild(X, 'legendPos'), 'val', 'r');
        if V = 't' then C.Legend := lgTop else if V = 'b' then C.Legend := lgBottom else if V = 'l' then C.Legend := lgLeft else C.Legend := lgRight;
      end;
      { 軸 }
      C.GridLines := False;
      Node := Pa.FirstChild;
      while Node <> nil do
      begin
        if Node.NodeType = ELEMENT_NODE then
        begin
          GName := CsXmlLocal(Node);
          if (GName = 'catAx') or (GName = 'valAx') or (GName = 'dateAx') then
          begin
            Ax := TDOMElement(Node);
            V := '';
            X := CsXmlChild(Ax, 'title');
            if X <> nil then V := ElemText(CsXmlChild(X, 'tx'));
            PosV := AxisPos(Ax);
            if (GName = 'valAx') and (not C.IsScatter or ((PosV <> 'b') and (PosV <> 't'))) then
            begin
              C.ValTitle := V;
              if CsXmlChild(Ax, 'majorGridlines') <> nil then C.GridLines := True;
              X := CsXmlChild(Ax, 'scaling');
              if X <> nil then
              begin
                if CsXmlChild(X, 'max') <> nil then begin C.ValMaxAuto := False; C.ValMax := ParseDbl(CsXmlAttr(CsXmlChild(X, 'max'), 'val'), 0); end;
                if CsXmlChild(X, 'min') <> nil then begin C.ValMinAuto := False; C.ValMin := ParseDbl(CsXmlAttr(CsXmlChild(X, 'min'), 'val'), 0); end;
              end;
              if CsXmlChild(Ax, 'majorUnit') <> nil then C.ValMajor := Max(0, ParseDbl(CsXmlAttr(CsXmlChild(Ax, 'majorUnit'), 'val'), 0));
              X := CsXmlChild(Ax, 'numFmt');
              if (X <> nil) and (CsXmlAttr(X, 'sourceLinked', '0') <> '1') and (CsXmlAttr(X, 'formatCode') <> 'General') then
                C.ValFormat := CsXmlAttr(X, 'formatCode');
              if (C.ChartType in [ctColPercent, ctBarPercent]) and (C.ValFormat = '0%') then C.ValFormat := '';
              if (CsXmlAttr(CsXmlChild(Ax, 'delete'), 'val', '0') = '1') then Skip('グラフの軸を消す設定');
            end
            else C.CatTitle := V;
          end;
        end;
        Node := Node.NextSibling;
      end;
      if C.IsPie then C.GridLines := True;
      { 文字のフォント }
      X := CsXmlChild(Cs, 'txPr');
      if X <> nil then
      begin
        N := CsXmlChild(CsXmlChild(CsXmlChild(CsXmlChild(X, 'p'), 'pPr'), 'defRPr'), 'latin');
        V := CsXmlAttr(N, 'typeface');
        if (V <> '') and (V[1] <> '+') then C.FontName := V;
      end;
      { 名前 }
      N := CsXmlChild(CsXmlChild(Gf, 'nvGraphicFramePr'), 'cNvPr');
      C.Name := CsXmlAttr(N, 'name');
      Result := TJSONObject.Create;
      try
        CsXlsxAnchorToJson(AAnchor, Result);
        Result.Add('kind', 'chart');
        if C.Name <> '' then Result.Add('name', C.Name);
        C.DoSave(Result);
      except
        Result.Free;
        Result := nil;
        raise;
      end;
    finally
      Doc.Free;
    end;
  finally
    C.Free;
  end;
end;

initialization
  CsRegisterObjKind('chart', TCsChart);
  CsRegisterXlsxObj('chart', @CsChartXlsxRead, @CsChartXlsxWrite);

end.
