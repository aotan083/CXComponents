{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPdf
  PDF に描く先（設計書 TCsheet_Extension_Design.md 4.3）と、印刷の割り付けを PDF のファイルに書く関数。
  fcl-pdf（FPC に付いている。修正 LGPL）を使う。LCL を使わない。
  - 座標は、描く先の決まり（ポイント・用紙の左上が 0）。PDF の座標（左下が 0）には、ここで直す。
  - 線・塗り・多角形・楕円・扇形・切り抜きは、PDF の図形の命令を、そのまま書く。
  - 文字は、埋め込んだ TrueType フォント（使った字だけ）で書く。fcl-pdf は文字の大きさを整数しか受け取らないので、
    100 pt の文字を「q 倍率 … cm」で縮めて、小数の大きさ・斜体を作る。太字のファイルがなければ、輪郭も塗って太く見せる。
  - 4 バイトの字（𠮷 など）は fcl-pdf で出ないので「〓」にして、数える。
  - フォントは CsPdfFonts.ini の表で決める。表にないものは、既定（同梱の BIZ UDゴシック）。.ttc は組み直して一時ファイルにし、
    書き終わったら消す。 }
unit uCsPdf;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, GraphType, IniFiles, fppdf, fpparsettf, FPImage, FPReadPNG, FPReadJPEG, FPReadGif,
  FPReadBMP, uCsData, uCsPaint, uCsPrintLayout, uCsPrintCells, uCsTtc;

type
  { 使うフォント 1 つ（名前と太さごと） }
  TCsPdfFont = class
  public
    Key: string;                 // 小文字の名前＋'|b'（太字）
    FileName: string;            // 読むファイル（.ttc のときは組み直した一時ファイル）
    TempFile: Boolean;           // FileName を書き終わったら消す
    FakeBold: Boolean;           // 太字のファイルがない（輪郭も塗る）
    PdfIndex: Integer;           // TPDFDocument.AddFont の番号
    Info: TTFFileInfo;           // 文字の幅を測る
    destructor Destroy; override;
  end;

  { PDF に描く先。BeginPage でページを足してから描く }
  TCsPdfPainter = class(TCsPainter)
  private
    FDoc: TPDFDocument;
    FPage: TPDFPage;
    FPageH: Double;              // PDF のページの高さ（座標を直すのに使う）
    FFonts: TStringList;         // Key → TCsPdfFont
    FImgData: array of RawByteString;
    FImgIndex: array of Integer;
    FIniFile, FDefaultFontFile, FFontDir, FOsSection: string;
    FIniLoaded: Boolean;
    FIni: TMemIniFile;
    FReplaced: Integer;
    procedure Raw(const S: string);
    function N(V: Double): string;
    function NY(V: Double): string;
    function ColorCmd(AColor: TGraphicsColor; AStroke: Boolean): string;
    function PenCmd(const APen: TCsPen): string;
    function GetFont(const AFont: TCsFontSpec): TCsPdfFont;
    function LoadFontFile(const AFile: string; AIndex: Integer; out ATemp: Boolean): string;
    function FindFontEntry(const AName: string; ABold: Boolean; out AFile: string; out AIndex: Integer): Boolean;
    procedure LoadIni;
    function Fix4Byte(const S: string): string;
    procedure ArcPath(CX, CY, RX, RY, A1, A2: Double; AMoveFirst: Boolean);
  public
    constructor Create;
    destructor Destroy; override;
    { ページを足す（ポイント。小数は丸める） }
    procedure BeginPage(AWidth, AHeight: Double);
    procedure SaveToFile(const AFileName: string);
    procedure SaveToStream(AStream: TStream);
    procedure FillRect(const R: TCsRectF; AColor: TGraphicsColor); override;
    procedure Line(X1, Y1, X2, Y2: Double; const APen: TCsPen); override;
    procedure Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Text(X, Y: Double; const S: string; const AFont: TCsFontSpec); override;
    procedure TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double); override;
    procedure Path(const ACmds: array of TCsPathCmd; const APen: TCsPen; AFill: TGraphicsColor); override;
    function TextWidth(const S: string; const AFont: TCsFontSpec): Double; override;
    function TextAscent(const AFont: TCsFontSpec): Double; override;
    function TextDescent(const AFont: TCsFontSpec): Double; override;
    procedure Image(const R: TCsRectF; const AData: RawByteString; const AExt: string); override;
    procedure PushClip(const R: TCsRectF); override;
    procedure PopClip; override;
    property Document: TPDFDocument read FDoc;
    { フォントの表（CsPdfFonts.ini）と既定のフォント。空なら CsPdfFontIni・CsPdfDefaultFont（その空はアプリのフォルダー） }
    property FontIniFile: string read FIniFile write FIniFile;
    property DefaultFontFile: string read FDefaultFontFile write FDefaultFontFile;
    { 「〓」に置き換えた 4 バイトの字の数 }
    property Replaced4Byte: Integer read FReplaced;
  end;

  { 書いた結果の報告 }
  TCsPdfReport = record
    Pages: Integer;              // 書いたページの数
    Replaced4Byte: Integer;      // 「〓」にした 4 バイトの字の数
  end;

var
  { フォントの表と既定のフォント。空なら、アプリのフォルダーの CsPdfFonts.ini・fonts\BIZUDGothic-Regular.ttf }
  CsPdfFontIni: string = '';
  CsPdfDefaultFont: string = '';

{ 割り付けたシート（いくつでも。順に続ける）を、1 つの PDF に書く。書くページがなければ ECsPrint }
function CsSavePdfLayouts(const ALayouts: array of TCsPrintLayout; const AFileName: string): TCsPdfReport;
{ シート 1 枚を、その印刷の設定で割り付けて PDF に書く。書いたページの数を返す }
function CsSavePdf(ASheet: TCsSheetData; const AFileName: string): Integer; overload;
function CsSavePdf(ASheet: TCsSheetData; const AFileName: string; out AReport: TCsPdfReport): Integer; overload;
{ ブックの全部のシートを、順に 1 つの PDF に書く }
function CsSavePdf(ABook: TCsWorkbook; const AFileName: string): Integer; overload;

implementation

const
  ClNone = TGraphicsColor($1FFFFFFF);
  BaseSize = 100;              // fcl-pdf に渡す文字の大きさ（これを縮める）
  ReplaceChar = '〓' + '';

function AppDir: string;
begin
  Result := ExtractFilePath(ParamStr(0));
end;

{ TCsPdfFont }

destructor TCsPdfFont.Destroy;
begin
  Info.Free;
  inherited Destroy;
end;

{ TCsPdfPainter }

constructor TCsPdfPainter.Create;
begin
  inherited Create;
  FDoc := TPDFDocument.Create(nil);
  FDoc.Options := [poPageOriginAtTop, poSubsetFont, poCompressFonts, poCompressText];
  FDoc.DefaultUnitOfMeasure := uomPixels;
  FDoc.StartDocument;
  FDoc.Sections.AddSection;
  FFonts := TStringList.Create;
  FFonts.Sorted := True;
  FFonts.OwnsObjects := True;
  {$IFDEF MSWINDOWS}
  FOsSection := 'Windows';
  {$ELSE}
  {$IFDEF DARWIN}
  FOsSection := 'Mac';
  {$ELSE}
  FOsSection := 'Linux';
  {$ENDIF}
  {$ENDIF}
end;

destructor TCsPdfPainter.Destroy;
var
  I: Integer;
begin
  FDoc.Free;
  for I := 0 to FFonts.Count - 1 do
    with TCsPdfFont(FFonts.Objects[I]) do
      if TempFile then SysUtils.DeleteFile(FileName);     // 組み直したフォントは残さない
  FFonts.Free;
  FIni.Free;
  inherited Destroy;
end;

procedure TCsPdfPainter.BeginPage(AWidth, AHeight: Double);
var
  Pp: TPDFPaper;
begin
  FPage := FDoc.Pages.AddPage;
  Pp := Default(TPDFPaper);
  Pp.W := Max(1, Round(AWidth));
  Pp.H := Max(1, Round(AHeight));
  Pp.Printable.T := 0;
  Pp.Printable.L := 0;
  Pp.Printable.R := Pp.W;
  Pp.Printable.B := Pp.H;
  FPage.Paper := Pp;
  FPage.PaperType := ptCustom;
  FPage.UnitOfMeasure := uomPixels;
  FDoc.Sections[0].AddPage(FPage);
  FPageH := FPage.Paper.H;
end;

procedure TCsPdfPainter.SaveToStream(AStream: TStream);
begin
  if FDoc.Pages.Count = 0 then raise ECsPrint.Create('PDF に書くページがありません');
  FDoc.SaveToStream(AStream);
end;

procedure TCsPdfPainter.SaveToFile(const AFileName: string);
var
  F: TFileStream;
begin
  if FDoc.Pages.Count = 0 then raise ECsPrint.Create('PDF に書くページがありません');
  F := TFileStream.Create(AFileName, fmCreate);
  try
    FDoc.SaveToStream(F);
  finally
    F.Free;
  end;
end;

procedure TCsPdfPainter.Raw(const S: string);
begin
  if FPage = nil then raise ECsPrint.Create('PDF のページがありません（BeginPage を先に呼ぶ）');
  FPage.AddObject(TPDFFreeFormString.Create(FDoc, S + CRLF));
end;

function TCsPdfPainter.N(V: Double): string;
var
  FS: TFormatSettings;
begin
  FS := DefaultFormatSettings;
  FS.DecimalSeparator := '.';
  if Abs(V) < 0.0005 then V := 0;
  Result := FormatFloat('0.###', V, FS);
end;

function TCsPdfPainter.NY(V: Double): string;
begin
  Result := N(FPageH - V);
end;

function TCsPdfPainter.ColorCmd(AColor: TGraphicsColor; AStroke: Boolean): string;
var
  C: LongWord;
begin
  C := LongWord(AColor);
  if (C and $FF000000) <> 0 then C := 0;      // 仕組みの色などは黒
  Result := N((C and $FF) / 255) + ' ' + N(((C shr 8) and $FF) / 255) + ' ' + N(((C shr 16) and $FF) / 255);
  if AStroke then Result := Result + ' RG' else Result := Result + ' rg';
end;

function TCsPdfPainter.PenCmd(const APen: TCsPen): string;
var
  W: Double;
begin
  W := Max(0.1, APen.Width);
  Result := ColorCmd(APen.Color, True) + ' ' + N(W) + ' w 0 J ';
  case APen.Dash of
    pdDash: Result := Result + '[' + N(W * 4) + ' ' + N(W * 2) + '] 0 d';
    pdDot: Result := Result + '[' + N(W) + ' ' + N(W * 1.5) + '] 0 d';
    pdDashDot: Result := Result + '[' + N(W * 4) + ' ' + N(W * 1.5) + ' ' + N(W) + ' ' + N(W * 1.5) + '] 0 d';
  else
    Result := Result + '[] 0 d';
  end;
end;

procedure TCsPdfPainter.FillRect(const R: TCsRectF; AColor: TGraphicsColor);
begin
  if AColor = ClNone then Exit;
  Raw('q ' + ColorCmd(AColor, False) + ' ' + N(R.Left) + ' ' + NY(R.Bottom) + ' ' + N(R.Right - R.Left) + ' ' +
    N(R.Bottom - R.Top) + ' re f Q');
end;

procedure TCsPdfPainter.Line(X1, Y1, X2, Y2: Double; const APen: TCsPen);
begin
  if APen.Color = ClNone then Exit;
  Raw('q ' + PenCmd(APen) + ' ' + N(X1) + ' ' + NY(Y1) + ' m ' + N(X2) + ' ' + NY(Y2) + ' l S Q');
  CsDrawHead(Self, X1, Y1, X2, Y2, APen, APen.HeadEnd);
  CsDrawHead(Self, X2, Y2, X1, Y1, APen, APen.HeadStart);
end;

function PaintOp(AStroke, AFill: Boolean): string;
begin
  if AStroke and AFill then Result := 'b'
  else if AFill then Result := 'f'
  else if AStroke then Result := 's'
  else Result := 'n';
end;

procedure TCsPdfPainter.Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor);
var
  S: string;
  I: Integer;
begin
  if (Length(P) < 2) or ((APen.Color = ClNone) and (AFill = ClNone)) then Exit;
  S := 'q ';
  if AFill <> ClNone then S := S + ColorCmd(AFill, False) + ' ';
  if APen.Color <> ClNone then S := S + PenCmd(APen) + ' ';
  for I := 0 to High(P) do
  begin
    S := S + N(P[I].X) + ' ' + NY(P[I].Y);
    if I = 0 then S := S + ' m ' else S := S + ' l ';
  end;
  Raw(S + PaintOp(APen.Color <> ClNone, AFill <> ClNone) + ' Q');
end;

{ 楕円の弧（PDF の座標。角度は度で反時計回り）を、90 度までのベジェ曲線に分けて書く }
procedure TCsPdfPainter.ArcPath(CX, CY, RX, RY, A1, A2: Double; AMoveFirst: Boolean);
var
  Segs, I: Integer;
  T1, T2, K, Step: Double;
  Cmd: string;
begin
  Segs := Max(1, Ceil(Abs(A2 - A1) / 90 - 1E-9));
  Step := (A2 - A1) / Segs;
  K := 4 / 3 * Tan(DegToRad(Step) / 4);
  T1 := DegToRad(A1);
  Cmd := '';
  if AMoveFirst then Cmd := N(CX + RX * Cos(T1)) + ' ' + N(CY + RY * Sin(T1)) + ' m ';
  for I := 1 to Segs do
  begin
    T2 := DegToRad(A1 + Step * I);
    Cmd := Cmd + N(CX + RX * (Cos(T1) - K * Sin(T1))) + ' ' + N(CY + RY * (Sin(T1) + K * Cos(T1))) + ' ' +
      N(CX + RX * (Cos(T2) + K * Sin(T2))) + ' ' + N(CY + RY * (Sin(T2) - K * Cos(T2))) + ' ' +
      N(CX + RX * Cos(T2)) + ' ' + N(CY + RY * Sin(T2)) + ' c ';
    T1 := T2;
  end;
  Raw(Cmd);
end;

procedure TCsPdfPainter.Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor);
var
  S: string;
begin
  if (APen.Color = ClNone) and (AFill = ClNone) then Exit;
  S := 'q ';
  if AFill <> ClNone then S := S + ColorCmd(AFill, False) + ' ';
  if APen.Color <> ClNone then S := S + PenCmd(APen);
  Raw(S);
  ArcPath((R.Left + R.Right) / 2, FPageH - (R.Top + R.Bottom) / 2, Abs(R.Right - R.Left) / 2,
    Abs(R.Bottom - R.Top) / 2, 0, 360, True);
  Raw('h ' + PaintOp(APen.Color <> ClNone, AFill <> ClNone) + ' Q');
end;

procedure TCsPdfPainter.Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor);
var
  S: string;
  CX, CY: Double;
begin
  if ((APen.Color = ClNone) and (AFill = ClNone)) or (Abs(ASweep) < 1E-9) then Exit;
  CX := (R.Left + R.Right) / 2;
  CY := FPageH - (R.Top + R.Bottom) / 2;
  S := 'q ';
  if AFill <> ClNone then S := S + ColorCmd(AFill, False) + ' ';
  if APen.Color <> ClNone then S := S + PenCmd(APen) + ' ';
  Raw(S + N(CX) + ' ' + N(CY) + ' m ' + N(CX + Abs(R.Right - R.Left) / 2 * Cos(DegToRad(AStart))) + ' ' +
    N(CY + Abs(R.Bottom - R.Top) / 2 * Sin(DegToRad(AStart))) + ' l');
  ArcPath(CX, CY, Abs(R.Right - R.Left) / 2, Abs(R.Bottom - R.Top) / 2, AStart, AStart + ASweep, False);
  Raw('h ' + PaintOp(APen.Color <> ClNone, AFill <> ClNone) + ' Q');
end;

procedure TCsPdfPainter.PushClip(const R: TCsRectF);
begin
  Raw('q ' + N(R.Left) + ' ' + NY(R.Bottom) + ' ' + N(Max(0, R.Right - R.Left)) + ' ' +
    N(Max(0, R.Bottom - R.Top)) + ' re W n');
end;

procedure TCsPdfPainter.PopClip;
begin
  Raw('Q');
end;

{ ---- フォント ---- }

procedure TCsPdfPainter.LoadIni;
var
  F: string;
begin
  if FIniLoaded then Exit;
  FIniLoaded := True;
  F := FIniFile;
  if F = '' then F := CsPdfFontIni;
  if F = '' then F := AppDir + 'CsPdfFonts.ini';
  if FileExists(F) then
    FIni := TMemIniFile.Create(F);
  FFontDir := '';
  if FIni <> nil then FFontDir := Trim(FIni.ReadString(FOsSection, 'FontDir', ''));
  if FFontDir = '' then FFontDir := AppDir + 'fonts';
end;

{ CsPdfFonts.ini の [Windows]・[Linux] の節：FontDir=フォルダー、名前=ファイル[,番号]。太字は「名前:Bold=…」 }
function TCsPdfPainter.FindFontEntry(const AName: string; ABold: Boolean; out AFile: string; out AIndex: Integer): Boolean;
var
  V, Key: string;
  P: Integer;
begin
  Result := False;
  AFile := '';
  AIndex := 0;
  LoadIni;
  if (FIni = nil) or (AName = '') then Exit;
  Key := AName;
  if ABold then Key := Key + ':Bold';
  V := Trim(FIni.ReadString(FOsSection, Key, ''));
  if V = '' then Exit;
  P := LastDelimiter(',', V);
  if (P > 0) and (StrToIntDef(Trim(Copy(V, P + 1, MaxInt)), -1) >= 0) then
  begin
    AIndex := StrToInt(Trim(Copy(V, P + 1, MaxInt)));
    V := Trim(Copy(V, 1, P - 1));
  end;
  if ExtractFilePath(V) = '' then V := IncludeTrailingPathDelimiter(FFontDir) + V;
  AFile := V;
  Result := FileExists(V);
end;

{ .ttc なら AIndex 番目を組み直して一時ファイルにする }
function TCsPdfPainter.LoadFontFile(const AFile: string; AIndex: Integer; out ATemp: Boolean): string;
var
  Data: RawByteString;
  G: TGUID;
begin
  ATemp := False;
  Result := AFile;
  if not SameText(ExtractFileExt(AFile), '.ttc') then Exit;
  Data := CsReadFileBytes(AFile);
  if CsTtcCount(Data) = 0 then Exit;
  CreateGUID(G);
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'cspdf_' +
    LowerCase(Copy(GUIDToString(G), 2, 8)) + '.ttf';
  CsWriteFileBytes(Result, CsTtcExtract(Data, AIndex));
  ATemp := True;
end;

function TCsPdfPainter.GetFont(const AFont: TCsFontSpec): TCsPdfFont;
var
  Key, FileN: string;
  I, Idx: Integer;
  Found: Boolean;
begin
  Key := LowerCase(AFont.Name);
  if AFont.Bold then Key := Key + '|b';
  I := FFonts.IndexOf(Key);
  if I >= 0 then Exit(TCsPdfFont(FFonts.Objects[I]));
  Result := TCsPdfFont.Create;
  try
    Result.Key := Key;
    Found := False;
    if AFont.Bold then Found := FindFontEntry(AFont.Name, True, FileN, Idx);
    if not Found then
    begin
      Found := FindFontEntry(AFont.Name, False, FileN, Idx);
      Result.FakeBold := AFont.Bold;
    end;
    if not Found then
    begin
      FileN := FDefaultFontFile;
      if FileN = '' then FileN := CsPdfDefaultFont;
      if FileN = '' then FileN := AppDir + 'fonts' + PathDelim + 'BIZUDGothic-Regular.ttf';
      Idx := 0;
      Result.FakeBold := AFont.Bold;
      if not FileExists(FileN) then raise ECsPrint.Create('PDF のフォントが見つかりません: ' + FileN);
    end;
    Result.FileName := LoadFontFile(FileN, Idx, Result.TempFile);
    Result.Info := TTFFileInfo.Create;
    Result.Info.LoadFromFile(Result.FileName);
    if Result.Info.Head.UnitsPerEm = 0 then raise ECsPrint.Create('PDF のフォントを読めません: ' + FileN);
    Result.PdfIndex := -1;            // PDF に足すのは、文字を書くとき（幅を測っただけのフォントは埋め込まない）
  except
    if Result.TempFile then SysUtils.DeleteFile(Result.FileName);
    Result.Free;
    raise;
  end;
  FFonts.AddObject(Key, Result);
end;

{ 4 バイトの字（UTF-8 の先頭が F0 以上）を「〓」に }
function TCsPdfPainter.Fix4Byte(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  Result := '';
  while I <= Length(S) do
  begin
    if Ord(S[I]) >= $F0 then
    begin
      Result := Result + ReplaceChar;
      Inc(FReplaced);
      Inc(I, 4);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

function TCsPdfPainter.TextWidth(const S: string; const AFont: TCsFontSpec): Double;
var
  F: TCsPdfFont;
  U: UnicodeString;
  I, Sum: Integer;
  C: Word;
begin
  Result := 0;
  if S = '' then Exit;
  F := GetFont(AFont);
  U := UTF8Decode(S);
  Sum := 0;
  I := 1;
  while I <= Length(U) do
  begin
    C := Ord(U[I]);
    if (C >= $D800) and (C <= $DBFF) then
    begin
      C := $3013;           // 〓
      Inc(I);
    end;
    Inc(Sum, F.Info.GetAdvanceWidth(F.Info.GetGlyphIndex(C)));
    Inc(I);
  end;
  Result := Sum / F.Info.Head.UnitsPerEm * AFont.Size;
end;

function TCsPdfPainter.TextAscent(const AFont: TCsFontSpec): Double;
var
  F: TCsPdfFont;
begin
  F := GetFont(AFont);
  Result := F.Info.Ascender / F.Info.Head.UnitsPerEm * AFont.Size;
  if Result <= 0 then Result := AFont.Size * 0.8;
end;

function TCsPdfPainter.TextDescent(const AFont: TCsFontSpec): Double;
var
  F: TCsPdfFont;
begin
  F := GetFont(AFont);
  Result := -F.Info.Descender / F.Info.Head.UnitsPerEm * AFont.Size;
  if Result <= 0 then Result := AFont.Size * 0.2;
end;

procedure TCsPdfPainter.Text(X, Y: Double; const S: string; const AFont: TCsFontSpec);
begin
  TextRot(X, Y, S, AFont, 0);
end;

{ 文字を (X, Y) を軸に、AAngle 度（画面で時計回りが正）回して書く。PDF の座標は上が正なので、回す向きは逆になる }
procedure TCsPdfPainter.TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double);
var
  F: TCsPdfFont;
  T, Cmd: string;
  K, W, LW, Phi, Cs, Sn, Sk: Double;
  Pn: TCsPen;

  { 回す前の位置（基準線の左端から U 右・V 下）を、回したあとの画面の座標にする }
  function RotX(U, V: Double): Double;
  begin
    Result := X + U * Cos(DegToRad(AAngle)) - V * Sin(DegToRad(AAngle));
  end;

  function RotY(U, V: Double): Double;
  begin
    Result := Y + U * Sin(DegToRad(AAngle)) + V * Cos(DegToRad(AAngle));
  end;

begin
  if (S = '') or (AFont.Size <= 0) or (AFont.Color = ClNone) then Exit;
  F := GetFont(AFont);
  T := Fix4Byte(S);
  K := AFont.Size / BaseSize;
  if AAngle = 0 then begin Cs := 1; Sn := 0; end   // 回さないときは、前と同じ数字（-0 を出さない）
  else begin Phi := -DegToRad(AAngle); Cs := Cos(Phi); Sn := Sin(Phi); end;
  if AFont.Italic then Sk := 0.2 else Sk := 0;
  Cmd := 'q ' + ColorCmd(AFont.Color, False);
  if F.FakeBold then
    Cmd := Cmd + ' 2 Tr ' + ColorCmd(AFont.Color, True) + ' ' + N(Max(0.3, AFont.Size * 0.035) / K) + ' w';
  // 行列：（斜体の傾き）→ 大きさ K → 回転。回さないとき（Phi = 0）は、K 0 傾き K と同じ
  Cmd := Cmd + ' ' + N(K * Cs) + ' ' + N(K * Sn) + ' ' + N(K * (Sk * Cs - Sn)) + ' ' + N(K * (Sk * Sn + Cs)) + ' ' +
    N(X) + ' ' + NY(Y) + ' cm';
  Raw(Cmd);
  if F.PdfIndex < 0 then F.PdfIndex := FDoc.AddFont(F.FileName, 'CsF' + IntToStr(FDoc.Fonts.Count));
  FPage.SetFont(F.PdfIndex, BaseSize);
  FPage.WriteText(0, FPageH, T);         // 座標を直すと (0, 0)。位置と大きさは上の cm で決まる
  Raw('Q');
  if AFont.Underline or AFont.StrikeOut then
  begin
    W := TextWidth(S, AFont);
    LW := Max(0.5, AFont.Size / 16);
    Pn := CsPen(AFont.Color, LW);
    if AFont.Underline then Line(RotX(0, AFont.Size * 0.12), RotY(0, AFont.Size * 0.12), RotX(W, AFont.Size * 0.12), RotY(W, AFont.Size * 0.12), Pn);
    if AFont.StrikeOut then Line(RotX(0, -AFont.Size * 0.3), RotY(0, -AFont.Size * 0.3), RotX(W, -AFont.Size * 0.3), RotY(W, -AFont.Size * 0.3), Pn);
  end;
end;

{ 線の並び。曲線は PDF の c（3 次のベジェ曲線）で書くので、なめらかになる。塗りは巻き数の規則（f・b）で、穴が空く }
procedure TCsPdfPainter.Path(const ACmds: array of TCsPathCmd; const APen: TCsPen; AFill: TGraphicsColor);
var
  S: string;
  I, Moves: Integer;
  HasDraw, Closed: Boolean;
  Sx, Sy, Ax, Ay, Ex, Ey, Bx, By: Double;
begin
  if (Length(ACmds) = 0) or ((APen.Color = ClNone) and (AFill = ClNone)) then Exit;
  S := 'q ';
  if AFill <> ClNone then S := S + ColorCmd(AFill, False) + ' ';
  if APen.Color <> ClNone then S := S + PenCmd(APen) + ' ';
  HasDraw := False;
  for I := 0 to High(ACmds) do
    with ACmds[I] do
      case Kind of
        pcMove: S := S + N(X1) + ' ' + NY(Y1) + ' m ';
        pcLine: begin S := S + N(X1) + ' ' + NY(Y1) + ' l '; HasDraw := True; end;
        pcCubic:
          begin
            S := S + N(X1) + ' ' + NY(Y1) + ' ' + N(X2) + ' ' + NY(Y2) + ' ' + N(X3) + ' ' + NY(Y3) + ' c ';
            HasDraw := True;
          end;
        pcClose: S := S + 'h ';
      end;
  if not HasDraw then Exit;
  Raw(S + PaintOp(APen.Color <> ClNone, AFill <> ClNone) + ' Q');
  { 矢じり：開いた線が 1 本のときだけ（始めの向きは、最初の点から、2 番目の点（曲線は、最初の制御点）へ。終わりも同じ） }
  if (APen.Color <> ClNone) and ((APen.HeadStart <> ahNone) or (APen.HeadEnd <> ahNone)) then
  begin
    Moves := 0;
    Closed := False;
    for I := 0 to High(ACmds) do
    begin
      if ACmds[I].Kind = pcMove then Inc(Moves);
      if ACmds[I].Kind = pcClose then Closed := True;
    end;
    if (Moves = 1) and not Closed and (ACmds[0].Kind = pcMove) and (Length(ACmds) >= 2) then
    begin
      Sx := ACmds[0].X1; Sy := ACmds[0].Y1;
      with ACmds[1] do
        if Kind = pcCubic then begin Ax := X1; Ay := Y1; end else begin Ax := X1; Ay := Y1; end;
      if (Ax = Sx) and (Ay = Sy) and (ACmds[1].Kind = pcCubic) then begin Ax := ACmds[1].X2; Ay := ACmds[1].Y2; end;
      if (Ax = Sx) and (Ay = Sy) and (ACmds[1].Kind = pcCubic) then begin Ax := ACmds[1].X3; Ay := ACmds[1].Y3; end;
      with ACmds[High(ACmds)] do
        if Kind = pcCubic then begin Ex := X3; Ey := Y3; Bx := X2; By := Y2; end
        else begin Ex := X1; Ey := Y1; Bx := Sx; By := Sy; end;
      if ACmds[High(ACmds)].Kind = pcLine then
        if High(ACmds) >= 2 then
        begin
          case ACmds[High(ACmds) - 1].Kind of
            pcCubic: begin Bx := ACmds[High(ACmds) - 1].X3; By := ACmds[High(ACmds) - 1].Y3; end;
            pcLine, pcMove: begin Bx := ACmds[High(ACmds) - 1].X1; By := ACmds[High(ACmds) - 1].Y1; end;
          end;
        end;
      if (Bx = Ex) and (By = Ey) and (ACmds[High(ACmds)].Kind = pcCubic) then begin Bx := ACmds[High(ACmds)].X1; By := ACmds[High(ACmds)].Y1; end;
      CsDrawHead(Self, Bx, By, Ex, Ey, APen, APen.HeadEnd);
      CsDrawHead(Self, Ax, Ay, Sx, Sy, APen, APen.HeadStart);
    end;
  end;
end;

{ ---- 画像 ---- }

procedure TCsPdfPainter.Image(const R: TCsRectF; const AData: RawByteString; const AExt: string);
var
  I, Idx: Integer;
  M: TMemoryStream;
  E: string;
  H: TFPCustomImageReaderClass;
begin
  if (AData = '') or (R.Right <= R.Left) or (R.Bottom <= R.Top) then Exit;
  Idx := -1;
  for I := 0 to High(FImgData) do
    if (Length(FImgData[I]) = Length(AData)) and (FImgData[I] = AData) then
    begin
      Idx := FImgIndex[I];
      Break;
    end;
  if Idx < 0 then
  begin
    E := LowerCase(AExt);
    if (E <> '') and (E[1] = '.') then Delete(E, 1, 1);
    if E = 'png' then H := TFPReaderPNG
    else if (E = 'jpg') or (E = 'jpeg') then H := TFPReaderJPEG
    else if E = 'gif' then H := TFPReaderGif
    else if E = 'bmp' then H := TFPReaderBMP
    else Exit;                                  // 読めない絵は描かない
    M := TMemoryStream.Create;
    try
      M.WriteBuffer(AData[1], Length(AData));
      M.Position := 0;
      try
        Idx := FDoc.Images.AddFromStream(M, H, False);
      except
        Exit;
      end;
    finally
      M.Free;
    end;
    I := Length(FImgData);
    SetLength(FImgData, I + 1);
    SetLength(FImgIndex, I + 1);
    FImgData[I] := AData;
    FImgIndex[I] := Idx;
  end;
  FPage.DrawImage(R.Left, R.Bottom, R.Right - R.Left, R.Bottom - R.Top, Idx);
end;

{ ---- 書く ---- }

function CsSavePdfLayouts(const ALayouts: array of TCsPrintLayout; const AFileName: string): TCsPdfReport;
var
  P: TCsPdfPainter;
  I, J: Integer;
begin
  Result := Default(TCsPdfReport);
  for I := 0 to High(ALayouts) do Inc(Result.Pages, ALayouts[I].PageCount);
  if Result.Pages = 0 then raise ECsPrint.Create('印刷するものがありません');
  P := TCsPdfPainter.Create;
  try
    for I := 0 to High(ALayouts) do
      for J := 0 to ALayouts[I].PageCount - 1 do
      begin
        P.BeginPage(ALayouts[I].PageW, ALayouts[I].PageH);
        CsPaintPrintPage(P, ALayouts[I], J);
      end;
    P.SaveToFile(AFileName);
    Result.Replaced4Byte := P.Replaced4Byte;
  finally
    P.Free;                     // 組み直したフォントの一時ファイルもここで消す
  end;
end;

function CsSavePdf(ASheet: TCsSheetData; const AFileName: string; out AReport: TCsPdfReport): Integer;
var
  L: TCsPrintLayout;
begin
  L := TCsPrintLayout.Create(ASheet, CsFontSpec('', 0));
  try
    L.FileName := ChangeFileExt(ExtractFileName(AFileName), '');
    L.Build;
    AReport := CsSavePdfLayouts([L], AFileName);
    Result := AReport.Pages;
  finally
    L.Free;
  end;
end;

function CsSavePdf(ASheet: TCsSheetData; const AFileName: string): Integer;
var
  Rp: TCsPdfReport;
begin
  Result := CsSavePdf(ASheet, AFileName, Rp);
end;

function CsSavePdf(ABook: TCsWorkbook; const AFileName: string): Integer;
var
  Ls: array of TCsPrintLayout;
  Sh: TCsSheetList;
  I: Integer;
begin
  Ls := nil;
  Sh := ABook.SheetList;
  SetLength(Ls, Length(Sh));
  try
    for I := 0 to High(Ls) do
    begin
      Ls[I] := TCsPrintLayout.Create(Sh[I], CsFontSpec('', 0));
      Ls[I].FileName := ChangeFileExt(ExtractFileName(AFileName), '');
      Ls[I].Build;
    end;
    Result := CsSavePdfLayouts(Ls, AFileName).Pages;
  finally
    for I := 0 to High(Ls) do Ls[I].Free;
  end;
end;

end.
