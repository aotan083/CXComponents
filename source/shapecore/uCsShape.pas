{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsShape
  図形（設計書 TCsheet_Extension_Design.md 5 章）。シートの上に浮かぶ物 TCsObj の子で、種類の名前は 'shape'。
  形は、直線・矢印の線・テキストボックスと、プリセット図形（uCsShapeGeom。ECMA-376 の 186 の形）。
  プリセット図形は、形の名前（Preset）と調整値（Adj）を持ち、解釈部で線の並びにして、描く先（TCsPainter）に描く。
  1 つの図形の回転（Rot。度）と、左右・上下の反転（FlipH・FlipV）を持つ。グループ・コネクターは、別の段（設計書 10 章）。
  描くのは、描く先（TCsPainter）に、ポイントの座標で。
  .cxls は JSON（DoSave・DoLoad）、xlsx は xdr:sp（図形）と xdr:cxnSp（線）の読み手・書き手を登録する。
  このユニットを uses すると、種類 'shape' と xlsx の読み書きが登録される。LCL を使わない。 }
unit uCsShape;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser, laz2_dom, LazUTF8, GraphType, uCsData, uCsPaint, uCsDataFile, uCsShapeGeom, uCRichText;

{ 書式付きの文字の、描く先で測る道具（使い終わったら Free） }
function CsShapeMeasurer(P: TCsPainter): TCRtMeasurer;

type
  TCsShapeKind = (skRect, skRoundRect, skEllipse, skTriangle, skRightArrow, skLine, skArrowLine, skTextBox,
    skLeftArrow, skUpArrow, skDownArrow, skLeftRightArrow, skUpDownArrow,
    skPreset,                            // 上の形以外のプリセット図形（名前は Preset）
    skFreeform);                         // 自由曲線・フリーフォーム（G5。形は Cust。xlsx の a:custGeom）
  TCsShapeHAlign = (shaLeft, shaCenter, shaRight);
  TCsShapeVAlign = (svaTop, svaMiddle, svaBottom);

  TCsShape = class(TCsObj)
  public
    Shape: TCsShapeKind;
    FillColor: TCsColor;                 // CsClNone は塗らない
    FillTransparency: Integer;           // 0〜100（%）
    LineColor: TCsColor;                 // CsClNone は線なし
    LineWidth: Double;                   // ポイント
    LineDash: TCsPenDash;
    HeadStart, HeadEnd: TCsArrowHead;
    Text: string;                        // 改行あり。Rich があるときは、その平文（検索などのため、SetRich が合わせる）
    Rich: string;                        // 書式付きの文字（uCRichText の JSON。'' は、書式なし＝Text を、図形の既定の文字の書式で描く）
    FontName: string;                    // '' は、描く先の既定
    FontSize: Double;                    // ポイント
    Bold, Italic, Underline: Boolean;
    FontColor: TCsColor;
    HAlign: TCsShapeHAlign;
    VAlign: TCsShapeVAlign;
    Inset: Double;                       // 文字の内側の余白（ポイント）
    LineUp: Boolean;                     // 線：始点が下（False は、上）。xlsx の flipV
    LineFlipH: Boolean;                  // 線：始点が右（False は、左）。xlsx の flipH
    StartName, EndName: string;          // 線：端をくっつけた物の名前（''は、くっつけない）
    StartSite, EndSite: Integer;         // 線：くっつけた接続点（1 上・2 右・3 下・4 左）
    Preset: string;                      // Shape が skPreset のときの、プリセット図形の名前（xlsx の prstGeom の prst と同じ）
    Cust: TCsPathCmds;                   // Shape が skFreeform のときの形。座標は、枠の中の割合（0〜1。左上が 0, 0）。曲線は 3 次のベジェ曲線
    Adj: array of Double;                // 調整値（形の定義の並びの順。空は、全部が既定の値。足りない分も既定の値）
    ConnKind: Integer;                   // 線：0 直線・1 折れ線（コネクター）・2 曲線（コネクター）。Excel の bentConnector3・curvedConnector3
    ConnVert: Boolean;                   // 折れ線・曲線：縦から出る（False は、横から出る。端のくっつけ先の向きで、本体が決める）
    Rot: Double;                         // 回転（度。時計回りが正。枠の中心が軸）。線にも効く
    constructor Create; override;
    { 形を決めて、その形の既定の見た目（塗り・線・矢じり・文字の置き方）にする。位置・大きさ・名前は変えない }
    procedure SetShape(AShape: TCsShapeKind);
    { 書式付きの文字を入れる（Text も合わせる）。読めない JSON は、何も変えない }
    procedure SetRich(const AJson: string);
    { 書式なしの文字にする（Rich を消す） }
    procedure SetPlain(const S: string);
    { 編集用（拡張設計書 10.8）。R は、描くときの枠（図形の中の座標・点。左上は 0,0 とは限らない）。
      RT に、測る道具・既定の書式・割り付けの幅を決める。Tr は文字の枠、Y0 は 1 行目の上端（縦の配置を入れた位置）。
      形の文字の枠が取れなければ False }
    function RichSetup(RT: TCRichText; AMeas: TCRtMeasurer; const R: TCsRectF; out Tr: TCsRectF; out Y0: Double): Boolean;
    { 編集のために、中身に今の文字を入れる（書式なしなら、図形の既定の書式・配置の 1 つの書式として） }
    procedure RichLoad(RT: TCRichText);
    { 中身の座標（文字の枠の左上が原点）→ 図形の中の座標（回転を入れる）、とその逆 }
    function RichToLocal(const R, Tr: TCsRectF; Y0, X, Y: Double): TCsPointF;
    function LocalToRich(const R, Tr: TCsRectF; Y0, PX, PY: Double): TCsPointF;
    { プリセット図形の名前から形を決める（上の形と同じ名前なら、その形）。知らない名前は False（形は変えない）。SetShape と同じく、見た目を既定にする }
    function SetPreset(const AName: string): Boolean;
    { 解釈部の形の名前（今の形から）。線・矢印の線は 'line'、テキストボックスは 'rect' }
    function GeomName: string;
    { 自由曲線（G5）：Cust を、W × H の絶対の座標の入れ物にして、解釈部の結果と同じ形で返す }
    procedure FreeEval(W, H: Double; out G: TCsGeomResult);
    { 形の結果（プリセットは解釈部、自由曲線は FreeEval）。描けなければ False }
    function EvalForm(W, H: Double; out G: TCsGeomResult): Boolean;
    { 自由曲線の頂点（moveTo・lnTo・cubicBezTo の終点）の数。つまみは、頂点の順（AdjHandle*） }
    function VertexCount: Integer;
    { 頂点 I を、割合の座標 (AX, AY)（0〜1 に収める）にする。曲線の制御点は、同じだけ動く }
    procedure MoveVertex(I: Integer; AX, AY: Double);
    { 左右・上下の反転（線では、始点の向き。LineFlipH・LineUp と同じ値）。回転の前に反転する }
    property FlipH: Boolean read LineFlipH write LineFlipH;
    property FlipV: Boolean read LineUp write LineUp;
    { ---- 画面の操作の計算（G2。TCsObj の口を実装する。座標は、枠の左上を 0, 0 とする、幅 W・高さ H のポイント。画面なし）----
      形の中の位置を、反転して回した枠の位置にする（FormToFrame）。逆は FrameToForm。
      HitFrame：回した枠の中（線は、線から 4 ポイント以内）。形の細かい輪郭は見ない。
      回転のつまみは、枠の上の辺の中央の 20 ポイント上（回した位置）。RotFromFrame：中心から見た角度（度。上が 0。ASnap で 15 度刻み）。
      変形のつまみ（黄色）：線・テキストボックスは 0。つまみを動かすと、位置に一番近くなる調整値を探して入れる }
    function SiteCount(W, H: Double): Integer; override;
    function SitePos(ASite: Integer; W, H: Double; out X, Y, Ang: Double): Boolean; override;
    function ConnPolyline(W, H: Double; out APts: TCsPointFs): Boolean; override;
    procedure SetConnVert(AVert: Boolean); override;
    function CanRotate: Boolean; override;
    function RotDeg: Double; override;
    procedure SetRotDeg(AValue: Double); override;
    procedure FormToFrame(AX, AY, W, H: Double; out OX, OY: Double); override;
    procedure FrameToForm(AX, AY, W, H: Double; out OX, OY: Double);
    function HitFrame(AX, AY, W, H: Double): Boolean; override;
    procedure RotHandleFrame(W, H: Double; out OX, OY: Double); override;
    function RotFromFrame(AX, AY, W, H: Double; ASnap: Boolean): Double; override;
    function AdjHandleCount(W, H: Double): Integer; override;
    function AdjHandleFrame(I: Integer; W, H: Double; out OX, OY: Double): Boolean; override;
    function SetAdjHandle(I: Integer; AX, AY, W, H: Double): Boolean; override;
    function ConnPts(const R: TCsRectF): TCsPointFs;     // 折れ線・曲線の線の、点の並び（R は枠。回転のあと。始点から終点へ）
    function IsLine: Boolean;
    function IsLineObj: Boolean; override;
    function EndsFlip(out AFlipH, AFlipV: Boolean): Boolean; override;
    procedure SetEndsFlip(AFlipH, AFlipV: Boolean); override;
    function GetEndLink(AEnd: Integer; out AName: string; out ASite: Integer): Boolean; override;
    procedure SetEndLink(AEnd: Integer; const AName: string; ASite: Integer); override;
    procedure DoSave(AObj: TJSONObject); override;
    procedure DoLoad(AObj: TJSONObject); override;
    procedure Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook); override;
    function AcceptsFormat: Boolean; override;
    function FormatStyle: TCsStyle; override;
    function ApplyFormat(const APatch: TCsStylePatch): Boolean; override;
  end;

const
  CsShapeKindNames: array[TCsShapeKind] of string =
    ('rect', 'roundRect', 'ellipse', 'triangle', 'rightArrow', 'line', 'arrowLine', 'textBox',
     'leftArrow', 'upArrow', 'downArrow', 'leftRightArrow', 'upDownArrow', 'preset', 'freeform');

{ 点の並びから、自由曲線を作る。閉じる・なめらかにする（Catmull-Rom を 3 次の曲線に）。
  ABox は、点を囲む四角（幅・高さは 1 以上にする。点と同じ座標系）。Cust は、その四角の中の割合。点が 2 つに満たなければ nil }
function CsFreeformMake(const APts: array of TCsPointF; AClosed, ASmooth: Boolean; out ABox: TCsRectF): TCsShape;

function CsShapeKindFromName(const AName: string; out AKind: TCsShapeKind): Boolean;
{ 塗りの色を、白と ATransparency %（0〜100）混ぜる（描く先に透明がないため） }
function CsShapeBlend(AColor: TCsColor; ATransparency: Integer): TCsColor;
{ 形の既定の大きさ（点）。シートに置くときに使う }
procedure CsShapeDefaultSize(AShape: TCsShapeKind; out AWidth, AHeight: Integer);
{ xlsx の読み手・書き手（登録は、このユニットの initialization） }
type
  { グループ（G4）。図形・線・グループ（入れ子）をまとめた物。グループ化するときと外すときだけ、中身が変わる。
    子の位置・大きさ（DX・DY・Width・Height。単位は点＝画素 96dpi）は、グループの「子の座標」（左上が 0, 0。ChildW × ChildH の広さ）。
    グループの枠（Width・Height）が変わると、子の位置と大きさを、その割合で広げ縮めて描く（線の太さ・文字の大きさは変えない）。
    子の Col・Row は使わない。グラフ・画像は入れない }
  TCsGroup = class(TCsObj)
  public
    Children: TCsObjs;                   // 子（グループが持つ。並びの順＝重なりの順）
    ChildW, ChildH: Integer;             // 子の座標の広さ（点）
    constructor Create; override;
    destructor Destroy; override;
    procedure Clear;
    { 子を足す（AObj は、グループのものになる）。位置・大きさは、子の座標 }
    procedure AddChild(AObj: TCsObj);
    function ChildCount: Integer;
    { 子 I の位置・大きさを、グループの枠の中の位置（点。グループの左上が 0, 0）で。枠の大きさに合わせて広げ縮めてある }
    procedure ChildBox(AIndex: Integer; out X, Y, W, H: Double);
    function IsGroup: Boolean; override;
    function UngroupChildren(out AChildren: TCsObjs): Boolean; override;
    function XlsxIdCount: Integer; override;
    procedure DoSave(AObj: TJSONObject); override;
    procedure DoLoad(AObj: TJSONObject); override;
    procedure Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook); override;
    function AcceptsFormat: Boolean; override;
    function FormatStyle: TCsStyle; override;
    function ApplyFormat(const APatch: TCsStylePatch): Boolean; override;
  end;

function CsShapeXlsxRead(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
function CsShapeXlsxWrite(AObj: TCsObj; ACtx: TCsXlsxPartWriter): string;

implementation

const
  ClNone = TGraphicsColor($1FFFFFFF);
  DefFillColor = TCsColor($F0E4D8);      // 薄い青（BGR）
  DefLineColor = TCsColor($B46E3C);      // 濃い青（BGR）

function CsShapeKindFromName(const AName: string; out AKind: TCsShapeKind): Boolean;
var
  K: TCsShapeKind;
begin
  for K := Low(TCsShapeKind) to High(TCsShapeKind) do
    if SameText(CsShapeKindNames[K], AName) then
    begin
      AKind := K;
      Exit(True);
    end;
  Result := False;
end;

function CsShapeBlend(AColor: TCsColor; ATransparency: Integer): TCsColor;
var
  T, R, G, B: Integer;

  function Mix(V: Integer): Integer;
  begin
    Result := Round(255 - (255 - V) * (100 - T) / 100);
  end;

begin
  T := EnsureRange(ATransparency, 0, 100);
  if (T = 0) or (AColor = CsClNone) or (AColor = CsClDefault) then Exit(AColor);
  R := Mix(AColor and $FF);
  G := Mix((AColor shr 8) and $FF);
  B := Mix((AColor shr 16) and $FF);
  Result := TCsColor(R or (G shl 8) or (B shl 16));
end;

procedure CsShapeDefaultSize(AShape: TCsShapeKind; out AWidth, AHeight: Integer);
begin
  case AShape of
    skLine, skArrowLine: begin AWidth := 120; AHeight := 1; end;
    skTextBox: begin AWidth := 140; AHeight := 40; end;
    skFreeform: begin AWidth := 100; AHeight := 80; end;
    skTriangle, skEllipse: begin AWidth := 100; AHeight := 80; end;
    skRightArrow, skLeftArrow, skLeftRightArrow: begin AWidth := 120; AHeight := 60; end;
    skUpArrow, skDownArrow, skUpDownArrow: begin AWidth := 60; AHeight := 120; end;
  else
    begin AWidth := 120; AHeight := 70; end;
  end;
end;

{ ---------- TCsShape ---------- }

constructor TCsShape.Create;
begin
  inherited Create;
  Kind := 'shape';
  Width := 120;
  Height := 70;
  SetShape(skRect);
end;

function TCsShape.IsLine: Boolean;
begin
  Result := Shape in [skLine, skArrowLine];
end;

function TCsShape.IsLineObj: Boolean;
begin
  Result := IsLine;
end;

function TCsShape.EndsFlip(out AFlipH, AFlipV: Boolean): Boolean;
begin
  AFlipH := LineFlipH;
  AFlipV := LineUp;
  Result := IsLine;
end;

procedure TCsShape.SetEndsFlip(AFlipH, AFlipV: Boolean);
begin
  LineFlipH := AFlipH;
  LineUp := AFlipV;
end;

function TCsShape.GetEndLink(AEnd: Integer; out AName: string; out ASite: Integer): Boolean;
begin
  if AEnd = 0 then begin AName := StartName; ASite := StartSite; end
  else begin AName := EndName; ASite := EndSite; end;
  Result := IsLine and (AName <> '') and (ASite <> 0);
end;

procedure TCsShape.SetEndLink(AEnd: Integer; const AName: string; ASite: Integer);
begin
  if (AName = '') or not (((ASite >= -4) and (ASite <= -1)) or ((ASite >= 1) and (ASite <= 64))) then begin ASite := 0; end;
  if AEnd = 0 then begin StartSite := ASite; if ASite = 0 then StartName := '' else StartName := AName; end
  else begin EndSite := ASite; if ASite = 0 then EndName := '' else EndName := AName; end;
end;

function RichDefault(S: TCsShape): TCRtFormat; forward;

procedure TCsShape.SetRich(const AJson: string);
var
  R: TCRichText;
begin
  R := TCRichText.Create;
  try
    if not R.CanPasteJson(AJson) then Exit;
    R.Json := AJson;
    Rich := R.Json;
    Text := R.Text;
  finally
    R.Free;
  end;
end;

function TCsShape.RichSetup(RT: TCRichText; AMeas: TCRtMeasurer; const R: TCsRectF; out Tr: TCsRectF; out Y0: Double): Boolean;
var
  W, H, X1, Y1, X2, Y2: Double;
  G: TCsGeomResult;
  GI: Integer;
begin
  Result := False;
  Y0 := 0;
  Tr := R;
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  if (W <= 0) or (H <= 0) or IsLine then Exit;
  if Shape = skFreeform then FreeEval(W, H, G)
  else
  begin
    GI := CsGeomFind(GeomName);
    if GI < 0 then GI := CsGeomFind('rect');
    CsGeomEval(GI, W, H, Adj, G);
  end;
  Tr := G.TextRect;
  if FlipH then begin X1 := W - Tr.Right; X2 := W - Tr.Left; Tr.Left := X1; Tr.Right := X2; end;
  if FlipV then begin Y1 := H - Tr.Bottom; Y2 := H - Tr.Top; Tr.Top := Y1; Tr.Bottom := Y2; end;
  Tr := CsRectF(R.Left + Tr.Left + Inset, R.Top + Tr.Top + Inset * 0.5, R.Left + Tr.Right - Inset, R.Top + Tr.Bottom - Inset * 0.5);
  RT.Measurer := AMeas;
  RT.DefaultFormat := RichDefault(Self);
  RT.LayoutWidth := Max(1, Tr.Right - Tr.Left);
  case VAlign of
    svaTop: Y0 := Tr.Top;
    svaBottom: Y0 := Tr.Bottom - RT.TotalHeight;
  else
    Y0 := (Tr.Top + Tr.Bottom - RT.TotalHeight) / 2;
  end;
  Result := True;
end;

procedure TCsShape.RichLoad(RT: TCRichText);
begin
  if Rich <> '' then RT.Json := Rich
  else
  begin
    RT.Text := Text;
    RT.SelectAll;
    case HAlign of
      shaCenter: RT.SetAlign(raCenter);
      shaRight: RT.SetAlign(raRight);
    end;
  end;
  RT.MoveDocEnd(False);
  RT.ClearUndo;
end;

function TCsShape.RichToLocal(const R, Tr: TCsRectF; Y0, X, Y: Double): TCsPointF;
var
  Cx, Cy, A, PX, PY: Double;
begin
  PX := Tr.Left + X;
  PY := Y0 + Y;
  Cx := (R.Left + R.Right) / 2;
  Cy := (R.Top + R.Bottom) / 2;
  A := DegToRad(Rot);
  Result.X := Cx + (PX - Cx) * Cos(A) - (PY - Cy) * Sin(A);
  Result.Y := Cy + (PX - Cx) * Sin(A) + (PY - Cy) * Cos(A);
end;

function TCsShape.LocalToRich(const R, Tr: TCsRectF; Y0, PX, PY: Double): TCsPointF;
var
  Cx, Cy, A, UX, UY: Double;
begin
  Cx := (R.Left + R.Right) / 2;
  Cy := (R.Top + R.Bottom) / 2;
  A := DegToRad(-Rot);
  UX := Cx + (PX - Cx) * Cos(A) - (PY - Cy) * Sin(A);
  UY := Cy + (PX - Cx) * Sin(A) + (PY - Cy) * Cos(A);
  Result.X := UX - Tr.Left;
  Result.Y := UY - Y0;
end;

procedure TCsShape.SetPlain(const S: string);
begin
  Rich := '';
  Text := S;
end;

procedure TCsShape.SetShape(AShape: TCsShapeKind);
begin
  Shape := AShape;
  FillColor := DefFillColor;
  FillTransparency := 0;
  LineColor := DefLineColor;
  LineWidth := 1.5;
  LineDash := pdSolid;
  HeadStart := ahNone;
  HeadEnd := ahNone;
  Text := '';
  FontName := '';
  FontSize := 11;
  Bold := False;
  Italic := False;
  Underline := False;
  FontColor := 0;
  HAlign := shaCenter;
  VAlign := svaMiddle;
  Inset := 5;
  LineUp := False;
  LineFlipH := False;
  StartName := ''; EndName := ''; StartSite := 0; EndSite := 0;
  ConnKind := 0; ConnVert := False;
  if AShape <> skPreset then Preset := '';
  if AShape <> skFreeform then Cust := nil;
  Adj := nil;
  Rot := 0;
  case AShape of
    skLine: FillColor := CsClNone;
    skArrowLine:
      begin
        FillColor := CsClNone;
        HeadEnd := ahTriangle;
      end;
    skTextBox:
      begin
        FillColor := CsClNone;
        LineColor := CsClNone;
        HAlign := shaLeft;
        VAlign := svaTop;
      end;
  end;
end;

const
  { 上の形（今までの 13 のうち、解釈部で描くもの）の、プリセットの名前 }
  LegacyPrst: array[TCsShapeKind] of string = ('rect', 'roundRect', 'ellipse', 'triangle', 'rightArrow', 'line', 'line', 'rect',
    'leftArrow', 'upArrow', 'downArrow', 'leftRightArrow', 'upDownArrow', '', '');

function TCsShape.GeomName: string;
begin
  if Shape = skPreset then Result := Preset else Result := LegacyPrst[Shape];
end;

procedure TCsShape.FreeEval(W, H: Double; out G: TCsGeomResult);
var
  K: Integer;
  Cm: TCsPathCmds;
begin
  G := Default(TCsGeomResult);
  Cm := Copy(Cust);
  for K := 0 to High(Cm) do
  begin
    Cm[K].X1 := Cm[K].X1 * W; Cm[K].Y1 := Cm[K].Y1 * H;
    Cm[K].X2 := Cm[K].X2 * W; Cm[K].Y2 := Cm[K].Y2 * H;
    Cm[K].X3 := Cm[K].X3 * W; Cm[K].Y3 := Cm[K].Y3 * H;
  end;
  SetLength(G.Paths, 1);
  G.Paths[0].Fill := gfNorm;
  G.Paths[0].Stroke := True;
  G.Paths[0].Cmds := Cm;
  G.TextRect := CsRectF(0, 0, W, H);
  G.HasTextRect := False;
end;

function TCsShape.EvalForm(W, H: Double; out G: TCsGeomResult): Boolean;
var
  GI: Integer;
begin
  G := Default(TCsGeomResult);
  Result := False;
  if (W <= 0) or (H <= 0) then Exit;
  if Shape = skFreeform then
  begin
    FreeEval(W, H, G);
    Exit(Length(Cust) > 0);
  end;
  GI := CsGeomFind(GeomName);
  if GI < 0 then Exit;
  CsGeomEval(GI, W, H, Adj, G);
  Result := True;
end;

function TCsShape.VertexCount: Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := 0 to High(Cust) do
    if Cust[K].Kind <> pcClose then Inc(Result);
end;

procedure TCsShape.MoveVertex(I: Integer; AX, AY: Double);
var
  K, N, Q: Integer;
  Dx0, Dy0: Double;
begin
  AX := EnsureRange(AX, 0, 1);
  AY := EnsureRange(AY, 0, 1);
  N := -1;
  for K := 0 to High(Cust) do
  begin
    if Cust[K].Kind = pcClose then Continue;
    Inc(N);
    if N <> I then Continue;
    if Cust[K].Kind = pcCubic then
    begin
      Dx0 := AX - Cust[K].X3; Dy0 := AY - Cust[K].Y3;
      Cust[K].X3 := AX; Cust[K].Y3 := AY;
      Cust[K].X2 := EnsureRange(Cust[K].X2 + Dx0, 0, 1); Cust[K].Y2 := EnsureRange(Cust[K].Y2 + Dy0, 0, 1);
    end
    else
    begin
      Dx0 := AX - Cust[K].X1; Dy0 := AY - Cust[K].Y1;
      Cust[K].X1 := AX; Cust[K].Y1 := AY;
    end;
    { 次が曲線なら、その出る側の制御点も }
    Q := K + 1;
    if (Q <= High(Cust)) and (Cust[Q].Kind = pcCubic) then
    begin
      Cust[Q].X1 := EnsureRange(Cust[Q].X1 + Dx0, 0, 1);
      Cust[Q].Y1 := EnsureRange(Cust[Q].Y1 + Dy0, 0, 1);
    end;
    Exit;
  end;
end;

function CsFreeformMake(const APts: array of TCsPointF; AClosed, ASmooth: Boolean; out ABox: TCsRectF): TCsShape;
var
  N, I, A, B, C, D: Integer;
  L, T, R, Bt, W, H: Double;
  P: array of TCsPointF;
  Cm: TCsPathCmds;
  P0, P1, P2, P3: TCsPointF;

  procedure Add(AKind: TCsPathCmdKind; X1, Y1, X2, Y2, X3, Y3: Double);
  begin
    SetLength(Cm, Length(Cm) + 1);
    Cm[High(Cm)].Kind := AKind;
    Cm[High(Cm)].X1 := X1; Cm[High(Cm)].Y1 := Y1;
    Cm[High(Cm)].X2 := X2; Cm[High(Cm)].Y2 := Y2;
    Cm[High(Cm)].X3 := X3; Cm[High(Cm)].Y3 := Y3;
  end;

begin
  Result := nil;
  ABox := CsRectF(0, 0, 0, 0);
  N := Length(APts);
  if N < 2 then Exit;
  SetLength(P, N);
  for I := 0 to N - 1 do P[I] := APts[I];
  L := P[0].X; R := L; T := P[0].Y; Bt := T;
  for I := 1 to N - 1 do
  begin
    L := Min(L, P[I].X); R := Max(R, P[I].X);
    T := Min(T, P[I].Y); Bt := Max(Bt, P[I].Y);
  end;
  W := Max(1, R - L);
  H := Max(1, Bt - T);
  ABox := CsRectF(L, T, L + W, T + H);
  Cm := nil;
  for I := 0 to N - 1 do P[I] := CsPointF((P[I].X - L) / W, (P[I].Y - T) / H);
  Add(pcMove, P[0].X, P[0].Y, 0, 0, 0, 0);
  if not ASmooth or (N < 3) then
    for I := 1 to N - 1 do Add(pcLine, P[I].X, P[I].Y, 0, 0, 0, 0)
  else
  begin
    { Catmull-Rom：区間 P1 → P2 の制御点は、P1 + (P2 - P0) / 6 と、P2 - (P3 - P1) / 6。端は同じ点を使う（閉じるときは、巡る） }
    for I := 0 to N - 2 + Ord(AClosed) do
    begin
      A := I - 1; B := I; C := I + 1; D := I + 2;
      if AClosed then
      begin
        A := (A + N) mod N; C := C mod N; D := D mod N;
      end
      else
      begin
        A := Max(A, 0); D := Min(D, N - 1);
      end;
      P0 := P[A]; P1 := P[B]; P2 := P[C]; P3 := P[D];
      Add(pcCubic, P1.X + (P2.X - P0.X) / 6, P1.Y + (P2.Y - P0.Y) / 6,
        P2.X - (P3.X - P1.X) / 6, P2.Y - (P3.Y - P1.Y) / 6, P2.X, P2.Y);
    end;
    for I := 0 to High(Cm) do
    begin
      Cm[I].X1 := EnsureRange(Cm[I].X1, 0, 1); Cm[I].Y1 := EnsureRange(Cm[I].Y1, 0, 1);
      Cm[I].X2 := EnsureRange(Cm[I].X2, 0, 1); Cm[I].Y2 := EnsureRange(Cm[I].Y2, 0, 1);
    end;
  end;
  if AClosed then Add(pcClose, 0, 0, 0, 0, 0, 0);
  Result := TCsShape.Create;
  Result.SetShape(skFreeform);
  Result.Cust := Cm;
  if not AClosed then Result.FillColor := CsClNone;
end;

function TCsShape.SetPreset(const AName: string): Boolean;
var
  K: TCsShapeKind;
begin
  Result := CsGeomFind(AName) >= 0;
  if not Result then Exit;
  for K := Low(TCsShapeKind) to High(TCsShapeKind) do
    if (K <> skLine) and (K <> skArrowLine) and (K <> skTextBox) and (K <> skPreset) and (LegacyPrst[K] = AName) then
    begin
      SetShape(K);
      Exit;
    end;
  Preset := AName;
  SetShape(skPreset);
end;

procedure TCsShape.DoSave(AObj: TJSONObject);
var
  Arr: TJSONArray;
  I: Integer;
begin
  AObj.Add('shape', CsShapeKindNames[Shape]);
  if Shape = skPreset then AObj.Add('prst', Preset);
  if (Shape = skFreeform) and (Length(Cust) > 0) then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(Cust) do
      with Cust[I] do
        case Kind of
          pcMove, pcLine: Arr.Add(TJSONArray.Create([Ord(Kind), X1, Y1]));
          pcCubic: Arr.Add(TJSONArray.Create([Ord(Kind), X1, Y1, X2, Y2, X3, Y3]));
        else
          Arr.Add(TJSONArray.Create([Ord(Kind)]));
        end;
    AObj.Add('cust', Arr);
  end;
  if Length(Adj) > 0 then
  begin
    Arr := TJSONArray.Create;
    for I := 0 to High(Adj) do Arr.Add(Adj[I]);
    AObj.Add('adj', Arr);
  end;
  if Rot <> 0 then AObj.Add('rot', Rot);
  AObj.Add('fill', Int64(FillColor));
  if FillTransparency <> 0 then AObj.Add('fillTransp', FillTransparency);
  AObj.Add('line', Int64(LineColor));
  AObj.Add('lineW', LineWidth);
  if LineDash <> pdSolid then AObj.Add('dash', Ord(LineDash));
  if HeadStart <> ahNone then AObj.Add('headStart', Ord(HeadStart));
  if (HeadEnd <> ahNone) or (Shape = skArrowLine) then AObj.Add('headEnd', Ord(HeadEnd));   // 矢印の線は、終点が「なし」でも書く（読むときの既定が三角のため）
  if Text <> '' then AObj.Add('text', Text);
  if Rich <> '' then AObj.Add('paras', (GetJSON(Rich) as TJSONObject).Extract(0));
  if FontName <> '' then AObj.Add('font', FontName);
  AObj.Add('size', FontSize);
  if Bold then AObj.Add('bold', True);
  if Italic then AObj.Add('italic', True);
  if Underline then AObj.Add('underline', True);
  AObj.Add('color', Int64(FontColor));
  AObj.Add('hAlign', Ord(HAlign));
  AObj.Add('vAlign', Ord(VAlign));
  AObj.Add('inset', Inset);
  if LineUp then AObj.Add('up', True);
  if LineFlipH then AObj.Add('flipH', True);
  { くっつけ：sCx・eCx は、接続点の番号（規格の並びで 1 から）。負は、前の版の 4 辺の番号（本体が、くっつけ先の形に合わせて直す） }
  if (StartName <> '') and (StartSite <> 0) then begin AObj.Add('sName', StartName); AObj.Add('sCx', StartSite); end;
  if (EndName <> '') and (EndSite <> 0) then begin AObj.Add('eName', EndName); AObj.Add('eCx', EndSite); end;
  if ConnKind <> 0 then AObj.Add('conn', ConnKind);
  if ConnVert then AObj.Add('connV', True);
end;

procedure TCsShape.DoLoad(AObj: TJSONObject);
var
  K: TCsShapeKind;
  Arr: TJSONArray;
  I: Integer;
begin
  if CsShapeKindFromName(AObj.Get('shape', 'rect'), K) then SetShape(K) else begin K := skRect; SetShape(skRect); end;
  if K = skPreset then
  begin
    Preset := AObj.Get('prst', '');
    if CsGeomFind(Preset) < 0 then begin Preset := ''; SetShape(skRect); end;   // 知らない形は、四角
  end;
  if K = skFreeform then
  begin
    Cust := nil;
    Arr := AObj.Find('cust', jtArray) as TJSONArray;
    if Arr <> nil then
      for I := 0 to Arr.Count - 1 do
        if Arr.Items[I] is TJSONArray then
          with TJSONArray(Arr.Items[I]) do
          begin
            SetLength(Cust, Length(Cust) + 1);
            Cust[High(Cust)] := Default(TCsPathCmd);
            if Count < 1 then Continue;
            Cust[High(Cust)].Kind := TCsPathCmdKind(EnsureRange(Items[0].AsInteger, 0, Ord(High(TCsPathCmdKind))));
            case Cust[High(Cust)].Kind of
              pcMove, pcLine:
                if Count >= 3 then begin Cust[High(Cust)].X1 := Items[1].AsFloat; Cust[High(Cust)].Y1 := Items[2].AsFloat; end;
              pcCubic:
                if Count >= 7 then
                begin
                  Cust[High(Cust)].X1 := Items[1].AsFloat; Cust[High(Cust)].Y1 := Items[2].AsFloat;
                  Cust[High(Cust)].X2 := Items[3].AsFloat; Cust[High(Cust)].Y2 := Items[4].AsFloat;
                  Cust[High(Cust)].X3 := Items[5].AsFloat; Cust[High(Cust)].Y3 := Items[6].AsFloat;
                end;
            end;
          end;
    if Length(Cust) = 0 then SetShape(skRect);
  end;
  Adj := nil;
  Arr := AObj.Find('adj', jtArray) as TJSONArray;
  if Arr <> nil then
  begin
    SetLength(Adj, Arr.Count);
    for I := 0 to Arr.Count - 1 do Adj[I] := Arr.Items[I].AsFloat;
  end;
  Rot := AObj.Get('rot', 0.0);
  FillColor := TCsColor(AObj.Get('fill', Int64(FillColor)));
  FillTransparency := EnsureRange(AObj.Get('fillTransp', 0), 0, 100);
  LineColor := TCsColor(AObj.Get('line', Int64(LineColor)));
  LineWidth := Max(0, AObj.Get('lineW', LineWidth));
  LineDash := TCsPenDash(EnsureRange(AObj.Get('dash', 0), 0, Ord(High(TCsPenDash))));
  HeadStart := TCsArrowHead(EnsureRange(AObj.Get('headStart', 0), 0, Ord(High(TCsArrowHead))));
  HeadEnd := TCsArrowHead(EnsureRange(AObj.Get('headEnd', Ord(HeadEnd)), 0, Ord(High(TCsArrowHead))));
  Text := AObj.Get('text', '');
  Rich := '';
  if AObj.Find('paras', jtArray) <> nil then SetRich('{"paras":' + AObj.Find('paras', jtArray).AsJSON + '}');
  FontName := AObj.Get('font', '');
  FontSize := AObj.Get('size', FontSize);
  if FontSize <= 0 then FontSize := 11;
  Bold := AObj.Get('bold', False);
  Italic := AObj.Get('italic', False);
  Underline := AObj.Get('underline', False);
  FontColor := TCsColor(AObj.Get('color', Int64(0)));
  HAlign := TCsShapeHAlign(EnsureRange(AObj.Get('hAlign', Ord(HAlign)), 0, Ord(High(TCsShapeHAlign))));
  VAlign := TCsShapeVAlign(EnsureRange(AObj.Get('vAlign', Ord(VAlign)), 0, Ord(High(TCsShapeVAlign))));
  Inset := Max(0, AObj.Get('inset', Inset));
  LineUp := AObj.Get('up', False);
  LineFlipH := AObj.Get('flipH', False);
  StartName := AObj.Get('sName', '');
  if AObj.Find('sCx') <> nil then StartSite := EnsureRange(AObj.Get('sCx', 0), -4, 64)
  else StartSite := -EnsureRange(AObj.Get('sSite', 0), 0, 4);
  EndName := AObj.Get('eName', '');
  if AObj.Find('eCx') <> nil then EndSite := EnsureRange(AObj.Get('eCx', 0), -4, 64)
  else EndSite := -EnsureRange(AObj.Get('eSite', 0), 0, 4);
  ConnKind := EnsureRange(AObj.Get('conn', 0), 0, 2);
  ConnVert := AObj.Get('connV', False);
  if (StartName = '') or (StartSite = 0) then begin StartName := ''; StartSite := 0; end;
  if (EndName = '') or (EndSite = 0) then begin EndName := ''; EndSite := 0; end;
end;

{ 文字を、幅 AW に収まる行に分ける（空白で切れるときは空白で、切れなければ字で） }
function WrapText(P: TCsPainter; const T: string; const F: TCsFontSpec; AW: Double): TStringArray;
var
  Paras: TStringArray;
  I, J, N, L, LastSp: Integer;
  Cur, Ch: string;

  procedure Push(const S: string);
  begin
    SetLength(Result, N + 1);
    Result[N] := S;
    Inc(N);
  end;

begin
  Result := nil;
  N := 0;
  Paras := StringReplace(T, #13, '', [rfReplaceAll]).Split([#10]);
  for I := 0 to High(Paras) do
  begin
    Cur := '';
    LastSp := 0;
    J := 1;
    while J <= Length(Paras[I]) do
    begin
      L := 1;
      if Ord(Paras[I][J]) >= $F0 then L := 4 else if Ord(Paras[I][J]) >= $E0 then L := 3
      else if Ord(Paras[I][J]) >= $C0 then L := 2;
      Ch := Copy(Paras[I], J, L);
      Inc(J, L);
      if (Cur <> '') and (AW > 0) and (P.TextWidth(Cur + Ch, F) > AW) then
      begin
        if (LastSp > 0) and (Ch <> ' ') then
        begin
          Push(Copy(Cur, 1, LastSp - 1));
          Cur := Copy(Cur, LastSp + 1, MaxInt);
        end
        else
        begin
          Push(Cur);
          Cur := '';
        end;
        LastSp := 0;
        if Ch = ' ' then Continue;
      end;
      Cur := Cur + Ch;
      if Ch = ' ' then LastSp := Length(Cur);
    end;
    Push(Cur);
  end;
end;

{ ボタン列の書式：文字（フォント・大きさ・太字・斜体・下線・色）・塗りの色・文字の置き場所 }
{ ---------- 画面の操作の計算（G2） ---------- }

{ 折れ線（横から出るなら、横・縦・横。縦から出るなら、縦・横・縦。真ん中で折れる）と、曲線（同じ向きの S 字の 3 次ベジェ）の点 }
function TCsShape.ConnPts(const R: TCsRectF): TCsPointFs;
var
  X1, Y1, X2, Y2, Xm, Ym, A, CosA, SinA, Cx, Cy, T, U: Double;
  N, I: Integer;
  Q: array[0..3] of TCsPointF;

  procedure Put(AIdx: Integer; AX, AY: Double);
  begin
    Result[AIdx] := CsPointF(AX, AY);
  end;

begin
  if LineFlipH then begin X1 := R.Right; X2 := R.Left; end else begin X1 := R.Left; X2 := R.Right; end;
  if LineUp then begin Y1 := R.Bottom; Y2 := R.Top; end else begin Y1 := R.Top; Y2 := R.Bottom; end;
  Xm := (X1 + X2) / 2;
  Ym := (Y1 + Y2) / 2;
  if ConnKind = 2 then
  begin
    if ConnVert then
    begin
      Q[0] := CsPointF(X1, Y1); Q[1] := CsPointF(X1, Ym); Q[2] := CsPointF(X2, Ym); Q[3] := CsPointF(X2, Y2);
    end
    else
    begin
      Q[0] := CsPointF(X1, Y1); Q[1] := CsPointF(Xm, Y1); Q[2] := CsPointF(Xm, Y2); Q[3] := CsPointF(X2, Y2);
    end;
    N := 24;
    SetLength(Result, N + 1);
    for I := 0 to N do
    begin
      T := I / N;
      U := 1 - T;
      Put(I, U * U * U * Q[0].X + 3 * U * U * T * Q[1].X + 3 * U * T * T * Q[2].X + T * T * T * Q[3].X,
             U * U * U * Q[0].Y + 3 * U * U * T * Q[1].Y + 3 * U * T * T * Q[2].Y + T * T * T * Q[3].Y);
    end;
  end
  else
  begin
    SetLength(Result, 4);
    if ConnVert then
    begin
      Put(0, X1, Y1); Put(1, X1, Ym); Put(2, X2, Ym); Put(3, X2, Y2);
    end
    else
    begin
      Put(0, X1, Y1); Put(1, Xm, Y1); Put(2, Xm, Y2); Put(3, X2, Y2);
    end;
  end;
  if Rot <> 0 then
  begin
    A := DegToRad(Rot);
    CosA := Cos(A);
    SinA := Sin(A);
    Cx := (R.Left + R.Right) / 2;
    Cy := (R.Top + R.Bottom) / 2;
    for I := 0 to High(Result) do
      Result[I] := CsPointF(Cx + (Result[I].X - Cx) * CosA - (Result[I].Y - Cy) * SinA,
                            Cy + (Result[I].X - Cx) * SinA + (Result[I].Y - Cy) * CosA);
  end;
end;

function TCsShape.SiteCount(W, H: Double): Integer;
var
  GI: Integer;
  G: TCsGeomResult;
begin
  Result := 0;
  if IsLine or (W <= 0) or (H <= 0) then Exit;
  GI := CsGeomFind(GeomName);
  if GI < 0 then Exit;
  CsGeomEval(GI, W, H, Adj, G);
  Result := Length(G.Cxns);
end;

function TCsShape.SitePos(ASite: Integer; W, H: Double; out X, Y, Ang: Double): Boolean;
var
  GI: Integer;
  G: TCsGeomResult;
begin
  Result := False;
  X := 0; Y := 0; Ang := 0;
  if IsLine or (W <= 0) or (H <= 0) or (ASite < 1) then Exit;
  GI := CsGeomFind(GeomName);
  if GI < 0 then Exit;
  CsGeomEval(GI, W, H, Adj, G);
  if ASite > Length(G.Cxns) then Exit;
  Ang := G.Cxns[ASite - 1].Ang;
  if FlipH then Ang := 180 - Ang;
  if FlipV then Ang := -Ang;
  Ang := Ang + Rot;
  Ang := Ang - 360 * Floor(Ang / 360);
  FormToFrame(G.Cxns[ASite - 1].X, G.Cxns[ASite - 1].Y, W, H, X, Y);
  Result := True;
end;

function TCsShape.ConnPolyline(W, H: Double; out APts: TCsPointFs): Boolean;
begin
  APts := nil;
  Result := False;
  if not IsLine or (ConnKind = 0) then Exit;
  APts := ConnPts(CsRectF(0, 0, W, H));
  Result := Length(APts) >= 2;
end;

procedure TCsShape.SetConnVert(AVert: Boolean);
begin
  if ConnKind <> 0 then ConnVert := AVert;
end;

function TCsShape.CanRotate: Boolean;
begin
  Result := True;
end;

function TCsShape.RotDeg: Double;
begin
  Result := Rot;
end;

procedure TCsShape.SetRotDeg(AValue: Double);
begin
  Rot := AValue;
end;

procedure TCsShape.FormToFrame(AX, AY, W, H: Double; out OX, OY: Double);
var
  A, C, S: Double;
begin
  if FlipH then AX := W - AX;
  if FlipV then AY := H - AY;
  A := DegToRad(Rot);
  C := Cos(A);
  S := Sin(A);
  OX := W / 2 + (AX - W / 2) * C - (AY - H / 2) * S;
  OY := H / 2 + (AX - W / 2) * S + (AY - H / 2) * C;
end;

procedure TCsShape.FrameToForm(AX, AY, W, H: Double; out OX, OY: Double);
var
  A, C, S, Ddx, Ddy: Double;
begin
  A := DegToRad(-Rot);
  C := Cos(A);
  S := Sin(A);
  Ddx := AX - W / 2;
  Ddy := AY - H / 2;
  OX := W / 2 + Ddx * C - Ddy * S;
  OY := H / 2 + Ddx * S + Ddy * C;
  if FlipH then OX := W - OX;
  if FlipV then OY := H - OY;
end;

function TCsShape.HitFrame(AX, AY, W, H: Double): Boolean;
var
  X, Y, X1, Y1, X2, Y2, Ddx, Ddy, T, L2: Double;
begin
  FrameToForm(AX, AY, W, H, X, Y);
  if IsLine then
  begin
    { 線：枠の対角線（反転は FrameToForm で戻した後なので、始点は左上・終点は右下として見る） }
    X1 := 0; Y1 := 0; X2 := W; Y2 := H;
    if H <= 1.01 then Y2 := 0;
    if W <= 1.01 then X2 := 0;
    Ddx := X2 - X1; Ddy := Y2 - Y1;
    L2 := Ddx * Ddx + Ddy * Ddy;
    if L2 = 0 then T := 0 else T := EnsureRange(((X - X1) * Ddx + (Y - Y1) * Ddy) / L2, 0, 1);
    Result := Sqr(X - (X1 + T * Ddx)) + Sqr(Y - (Y1 + T * Ddy)) <= 16;
    Exit;
  end;
  Result := (X >= 0) and (X <= W) and (Y >= 0) and (Y <= H);
end;

procedure TCsShape.RotHandleFrame(W, H: Double; out OX, OY: Double);
var
  A, C, S, Ddx, Ddy: Double;
begin
  A := DegToRad(Rot);
  C := Cos(A);
  S := Sin(A);
  Ddx := 0;
  Ddy := -H / 2 - 20;
  OX := W / 2 + Ddx * C - Ddy * S;
  OY := H / 2 + Ddx * S + Ddy * C;
end;

function TCsShape.RotFromFrame(AX, AY, W, H: Double; ASnap: Boolean): Double;
begin
  Result := RadToDeg(ArcTan2(AX - W / 2, -(AY - H / 2)));     // 上が 0、時計回りが正
  if Result < 0 then Result := Result + 360;
  if ASnap then Result := Round(Result / 15) * 15;
  Result := Frac(Round(Result * 100) / 100 / 360) * 360;
  if Result < 0 then Result := Result + 360;
  if Abs(Result - 360) < 1e-9 then Result := 0;
end;

{ 自由曲線の頂点 I の、割合の座標 }
function FreeVertex(S: TCsShape; I: Integer; out AX, AY: Double): Boolean;
var
  K, N: Integer;
begin
  Result := False;
  AX := 0; AY := 0;
  N := -1;
  for K := 0 to High(S.Cust) do
  begin
    if S.Cust[K].Kind = pcClose then Continue;
    Inc(N);
    if N <> I then Continue;
    if S.Cust[K].Kind = pcCubic then begin AX := S.Cust[K].X3; AY := S.Cust[K].Y3; end
    else begin AX := S.Cust[K].X1; AY := S.Cust[K].Y1; end;
    Exit(True);
  end;
end;

function TCsShape.AdjHandleCount(W, H: Double): Integer;
var
  GI: Integer;
  G: TCsGeomResult;
begin
  Result := 0;
  if Shape = skFreeform then
  begin
    if (W > 0) and (H > 0) then Result := VertexCount;
    Exit;
  end;
  if IsLine or (Shape = skTextBox) or (W <= 0) or (H <= 0) then Exit;
  GI := CsGeomFind(GeomName);
  if GI < 0 then Exit;
  CsGeomEval(GI, W, H, Adj, G);
  Result := Length(G.Handles);
end;

function TCsShape.AdjHandleFrame(I: Integer; W, H: Double; out OX, OY: Double): Boolean;
var
  GI: Integer;
  FX0, FY0: Double;
  G: TCsGeomResult;
begin
  Result := False;
  OX := 0; OY := 0;
  if (AdjHandleCount(W, H) <= I) or (I < 0) then Exit;
  if Shape = skFreeform then
  begin
    if not FreeVertex(Self, I, FX0, FY0) then Exit;
    FormToFrame(FX0 * W, FY0 * H, W, H, OX, OY);
    Exit(True);
  end;
  GI := CsGeomFind(GeomName);
  CsGeomEval(GI, W, H, Adj, G);
  FormToFrame(G.Handles[I].X, G.Handles[I].Y, W, H, OX, OY);
  Result := True;
end;

function TCsShape.SetAdjHandle(I: Integer; AX, AY, W, H: Double): Boolean;
var
  GI, N, K, Pass, Which, Q: Integer;
  G: TCsGeomResult;
  Hd: TCsGeomHandle;
  Cur, Old: array of Double;
  FX, FY, Lo, Hi, M1, M2, D1, D2, Span: Double;

  function DistWith(AIdx: Integer; AVal: Double): Double;
  var
    T: array of Double;
    R: TCsGeomResult;
  begin
    T := Copy(Cur);
    T[AIdx] := AVal;
    CsGeomEval(GI, W, H, T, R);
    Result := Sqr(R.Handles[I].X - FX) + Sqr(R.Handles[I].Y - FY);
  end;

begin
  Result := False;
  if (I < 0) or (AdjHandleCount(W, H) <= I) then Exit;
  if Shape = skFreeform then
  begin
    FrameToForm(AX, AY, W, H, FX, FY);
    MoveVertex(I, FX / W, FY / H);
    Exit(True);
  end;
  GI := CsGeomFind(GeomName);
  CsGeomEval(GI, W, H, Adj, G);
  Hd := G.Handles[I];
  N := CsGeomAdjCount(GI);
  SetLength(Cur, N);
  SetLength(Old, N);
  for K := 0 to N - 1 do
  begin
    if K < Length(Adj) then Cur[K] := Adj[K] else Cur[K] := CsGeomAdjDefault(GI, K);
    Old[K] := Cur[K];
  end;
  FrameToForm(AX, AY, W, H, FX, FY);
  { 調整値ごとに、つまみの位置が目の位置に一番近くなる値を探す（粗く 24 か所を見て、一番近い所の前後を、黄金分割で詰める）。
    2 つの調整値を持つつまみは、交互に 2 回ずつ }
  for Pass := 1 to 2 do
    for Which := 0 to 1 do
    begin
      if Which = 0 then K := Hd.AdjX else K := Hd.AdjY;
      if (K < 0) or (K >= N) then Continue;
      if Which = 0 then begin Lo := Hd.MinX; Hi := Hd.MaxX; end else begin Lo := Hd.MinY; Hi := Hd.MaxY; end;
      if Hi <= Lo then Continue;
      Span := Hi - Lo;
      M1 := Lo; D1 := 1E300;
      for Q := 0 to 24 do
      begin
        D2 := DistWith(K, Lo + Span * Q / 24);
        if D2 < D1 then begin D1 := D2; M1 := Lo + Span * Q / 24; end;
      end;
      D2 := Lo;
      Lo := Max(D2, M1 - Span / 24);
      Hi := Min(D2 + Span, M1 + Span / 24);
      for Q := 1 to 40 do
      begin
        M1 := Lo + (Hi - Lo) * 0.381966;
        M2 := Lo + (Hi - Lo) * 0.618034;
        if DistWith(K, M1) < DistWith(K, M2) then Hi := M2 else Lo := M1;
      end;
      Cur[K] := Round((Lo + Hi) / 2);
    end;
  for K := 0 to N - 1 do
    if Cur[K] <> Old[K] then Result := True;
  if Result then
  begin
    SetLength(Adj, N);
    for K := 0 to N - 1 do Adj[K] := Cur[K];
  end;
end;

function TCsShape.AcceptsFormat: Boolean;
begin
  Result := True;
end;

function TCsShape.FormatStyle: TCsStyle;
begin
  Result := CsDefaultStyle;
  Result.FontName := FontName;
  Result.FontSize := FontSize;
  Result.Bold := Bold;
  Result.Italic := Italic;
  if Underline then Result.Underline := ulSingle else Result.Underline := ulNone;
  Result.FontColor := FontColor;
  Result.FillColor := FillColor;
  case HAlign of
    shaLeft: Result.HAlign := haLeft;
    shaCenter: Result.HAlign := haCenter;
    shaRight: Result.HAlign := haRight;
  end;
  case VAlign of
    svaTop: Result.VAlign := vaTop;
    svaMiddle: Result.VAlign := vaMiddle;
    svaBottom: Result.VAlign := vaBottom;
  end;
end;

function TCsShape.ApplyFormat(const APatch: TCsStylePatch): Boolean;
var
  St: TCsStyle;
  RT: TCRichText;
begin
  Result := APatch.Fields <> [];
  St := APatch.Style;
  if spFontName in APatch.Fields then FontName := St.FontName;
  if spFontSize in APatch.Fields then FontSize := St.FontSize;
  if spBold in APatch.Fields then Bold := St.Bold;
  if spItalic in APatch.Fields then Italic := St.Italic;
  if spUnderline in APatch.Fields then Underline := St.Underline <> ulNone;
  if spFontColor in APatch.Fields then
    if St.FontColor = CsClDefault then FontColor := 0 else FontColor := St.FontColor;
  if spFill in APatch.Fields then FillColor := St.FillColor;
  if spHAlign in APatch.Fields then
    case St.HAlign of
      haCenter: HAlign := shaCenter;
      haRight: HAlign := shaRight;
    else
      HAlign := shaLeft;
    end;
  if (spHAlign in APatch.Fields) and (Rich <> '') then
  begin
    { 書式付きの文字は、段落ごとに配置を持つので、全部の段落を合わせる }
    RT := TCRichText.Create;
    try
      RT.Json := Rich;
      RT.SelectAll;
      case HAlign of
        shaCenter: RT.SetAlign(raCenter);
        shaRight: RT.SetAlign(raRight);
      else
        RT.SetAlign(raLeft);
      end;
      Rich := RT.Json;
    finally
      RT.Free;
    end;
  end;
  if spVAlign in APatch.Fields then
    case St.VAlign of
      vaMiddle: VAlign := svaMiddle;
      vaBottom: VAlign := svaBottom;
    else
      VAlign := svaTop;
    end;
end;

{ 書式付きの文字の、測る道具（描く先で測る）と、書式の変換 }
type
  TCsRtMeasurer = class(TCRtMeasurer)
  private
    FP: TCsPainter;
  public
    constructor Create(AP: TCsPainter);
    function CharWidth(const ACh: string; const F: TCRtFormat): Double; override;
    function Ascent(const F: TCRtFormat): Double; override;
    function Descent(const F: TCRtFormat): Double; override;
  end;

function RichSpec(const F: TCRtFormat): TCsFontSpec;
begin
  if F.Name = 'sans-serif' then Result := CsFontSpec('', F.Size, F.Color) else Result := CsFontSpec(F.Name, F.Size, F.Color);
  Result.Bold := F.Bold = rtOn;
  Result.Italic := F.Italic = rtOn;
  Result.Underline := F.Underline in [ruSingle, ruDouble];
  Result.StrikeOut := F.Strike = rtOn;
end;

constructor TCsRtMeasurer.Create(AP: TCsPainter);
begin
  inherited Create;
  FP := AP;
end;

function TCsRtMeasurer.CharWidth(const ACh: string; const F: TCRtFormat): Double;
begin
  Result := FP.TextWidth(ACh, RichSpec(F));
end;

function TCsRtMeasurer.Ascent(const F: TCRtFormat): Double;
begin
  Result := FP.TextAscent(RichSpec(F));
end;

function TCsRtMeasurer.Descent(const F: TCRtFormat): Double;
begin
  Result := FP.TextDescent(RichSpec(F));
end;

function CsShapeMeasurer(P: TCsPainter): TCRtMeasurer;
begin
  Result := TCsRtMeasurer.Create(P);
end;

{ 図形の既定の文字の書式（まとまりに指定がない項目に使う） }
function RichDefault(S: TCsShape): TCRtFormat;
begin
  Result := CRtNoFormat;
  Result.Name := S.FontName;
  Result.Size := S.FontSize;
  if S.Bold then Result.Bold := rtOn else Result.Bold := rtOff;
  if S.Italic then Result.Italic := rtOn else Result.Italic := rtOff;
  if S.Underline then Result.Underline := ruSingle else Result.Underline := ruNone;
  Result.Strike := rtOff;
  Result.Script := rsNormal;
  Result.HasColor := True;
  Result.Color := S.FontColor;
end;

procedure TCsShape.Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook);
var
  Pen, PathPen: TCsPen;
  HS, HE: TCsArrowHead;
  Fill, PFill: TGraphicsColor;
  W, H, Cx, Cy, A, CosA, SinA, X1, Y1, X2, Y2: Double;
  I, J, GI: Integer;
  G: TCsGeomResult;
  Cm: TCsPathCmds;
  F: TCsFontSpec;
  Tr, ClipR: TCsRectF;
  Invisible, Rotated: Boolean;
  Lines: TStringArray;
  Pts: TCsPointFs;
  Asc, Desc, LH, Total, X, Y, Tw, Tx, Ty: Double;
  RT: TCRichText;
  Ms: TCsRtMeasurer;
  Ln: TCRtLine;
  Fr: TCRtFrag;
  K: Integer;
  Shf: Double;

  { 回す前の位置（ページの座標）を、枠の中心を軸に回した位置にする }
  procedure RotPt(AX, AY: Double; out OX, OY: Double);
  begin
    OX := Cx + (AX - Cx) * CosA - (AY - Cy) * SinA;
    OY := Cy + (AX - Cx) * SinA + (AY - Cy) * CosA;
  end;

  { 形の中の位置（左上が 0, 0）を、反転して、回した、ページの位置にする }
  procedure FormPt(AX, AY: Double; out OX, OY: Double);
  begin
    if FlipH then AX := W - AX;
    if FlipV then AY := H - AY;
    RotPt(R.Left + AX, R.Top + AY, OX, OY);
  end;

begin
  W := R.Right - R.Left;
  H := R.Bottom - R.Top;
  Cx := (R.Left + R.Right) / 2;
  Cy := (R.Top + R.Bottom) / 2;
  A := DegToRad(Rot);
  CosA := Cos(A);
  SinA := Sin(A);
  Rotated := Rot <> 0;
  if LineColor = CsClNone then Pen := CsNoPen
  else Pen := CsPen(LineColor, Max(0.25, LineWidth), LineDash);
  Pen.HeadStart := HeadStart;
  Pen.HeadEnd := HeadEnd;
  if IsLine then
  begin
    { 枠の対角線。始点は、既定で左上（LineFlipH で右・LineUp で下）。高さ（幅）が 1 点以下なら、水平（垂直）の線 }
    if LineFlipH then begin X1 := R.Right; X2 := R.Left; end else begin X1 := R.Left; X2 := R.Right; end;
    if LineUp then begin Y1 := R.Bottom; Y2 := R.Top; end else begin Y1 := R.Top; Y2 := R.Bottom; end;
    if H <= 1.01 then begin Y1 := R.Top; Y2 := R.Top; end;
    if W <= 1.01 then begin X1 := R.Left; X2 := R.Left; end;
    if ConnKind <> 0 then
    begin
      { コネクター：点をつなぐ。矢じりは、最初の線の始点と最後の線の終点だけ }
      Pts := ConnPts(R);
      for I := 0 to High(Pts) - 1 do
      begin
        PathPen := Pen;
        if I > 0 then PathPen.HeadStart := ahNone;
        if I < High(Pts) - 1 then PathPen.HeadEnd := ahNone;
        P.Line(Pts[I].X, Pts[I].Y, Pts[I + 1].X, Pts[I + 1].Y, PathPen);
      end;
      Exit;
    end;
    if Rotated then
    begin
      RotPt(X1, Y1, X1, Y1);
      RotPt(X2, Y2, X2, Y2);
    end;
    P.Line(X1, Y1, X2, Y2, Pen);
    Exit;
  end;
  HS := Pen.HeadStart;
  HE := Pen.HeadEnd;
  Pen.HeadStart := ahNone;
  Pen.HeadEnd := ahNone;
  if FillColor = CsClNone then Fill := ClNone else Fill := CsShapeBlend(FillColor, FillTransparency);
  Invisible := (Fill = ClNone) and (Pen.Color = ClNone);
  if (W <= 0) or (H <= 0) then Exit;
  if Shape = skFreeform then FreeEval(W, H, G)
  else
  begin
    GI := CsGeomFind(GeomName);
    if GI < 0 then GI := CsGeomFind('rect');
    CsGeomEval(GI, W, H, Adj, G);
  end;
  { 形：線の入れ物ごとに、反転・回転して描く。塗り方（暗く・明るく・塗らない）と、線を引くかは、定義のとおり }
  if not Invisible then
    for I := 0 to High(G.Paths) do
    begin
      if G.Paths[I].Fill = gfNone then PFill := ClNone else PFill := CsGeomShade(Fill, G.Paths[I].Fill);
      if G.Paths[I].Stroke then PathPen := Pen else PathPen := CsNoPen;
      { 始点・終点の矢じりは、塗らずに線だけを引く開いた線に付ける（コネクター・円弧）。閉じた形の線には付けない }
      if (G.Paths[I].Fill = gfNone) and G.Paths[I].Stroke then
      begin
        PathPen.HeadStart := HS;
        PathPen.HeadEnd := HE;
      end;
      if (PFill = ClNone) and (PathPen.Color = ClNone) then Continue;
      Cm := Copy(G.Paths[I].Cmds);
      for J := 0 to High(Cm) do
        case Cm[J].Kind of
          pcMove, pcLine: FormPt(Cm[J].X1, Cm[J].Y1, Cm[J].X1, Cm[J].Y1);
          pcCubic:
            begin
              FormPt(Cm[J].X1, Cm[J].Y1, Cm[J].X1, Cm[J].Y1);
              FormPt(Cm[J].X2, Cm[J].Y2, Cm[J].X2, Cm[J].Y2);
              FormPt(Cm[J].X3, Cm[J].Y3, Cm[J].X3, Cm[J].Y3);
            end;
        end;
      P.Path(Cm, PathPen, PFill);
    end;
  { 文字 }
  if Text = '' then Exit;
  F := CsFontSpec(FontName, FontSize, FontColor);
  F.Bold := Bold;
  F.Italic := Italic;
  F.Underline := Underline;
  { 文字の枠：定義の枠を、反転した位置にして、ページの座標にする（文字は、反転しても裏返さない） }
  Tr := G.TextRect;
  if FlipH then begin X1 := W - Tr.Right; X2 := W - Tr.Left; Tr.Left := X1; Tr.Right := X2; end;
  if FlipV then begin Y1 := H - Tr.Bottom; Y2 := H - Tr.Top; Tr.Top := Y1; Tr.Bottom := Y2; end;
  Tr := CsRectF(R.Left + Tr.Left + Inset, R.Top + Tr.Top + Inset * 0.5, R.Left + Tr.Right - Inset, R.Top + Tr.Bottom - Inset * 0.5);
  RT := nil;
  Ms := nil;
  Lines := nil;
  Asc := P.TextAscent(F);
  Desc := P.TextDescent(F);
  LH := Asc + Desc;
  if Rich <> '' then
  begin
    { 書式付き：行への割り付けは、中身（uCRichText）で行う }
    RT := TCRichText.Create;
    Ms := TCsRtMeasurer.Create(P);
    RT.Measurer := Ms;
    RT.DefaultFormat := RichDefault(Self);
    RT.Json := Rich;
    RT.LayoutWidth := Tr.Right - Tr.Left;
    Total := RT.TotalHeight;
  end
  else
  begin
    Lines := WrapText(P, Text, F, Tr.Right - Tr.Left);
    Total := LH * Length(Lines);
  end;
  case VAlign of
    svaTop: Y := Tr.Top;
    svaBottom: Y := Tr.Bottom - Total;
  else
    Y := (Tr.Top + Tr.Bottom - Total) / 2;
  end;
  { 切り抜き：回していなければ枠。回していれば、回した枠を囲む四角 }
  ClipR := R;
  if Rotated then
  begin
    X1 := Abs(W * CosA) + Abs(H * SinA);
    Y1 := Abs(W * SinA) + Abs(H * CosA);
    ClipR := CsRectF(Cx - X1 / 2, Cy - Y1 / 2, Cx + X1 / 2, Cy + Y1 / 2);
  end;
  P.PushClip(ClipR);
  try
    if RT <> nil then
      for I := 0 to RT.LineCount - 1 do
      begin
        Ln := RT.Line(I);
        for K := 0 to High(Ln.Frags) do
        begin
          Fr := Ln.Frags[K];
          Shf := 0;
          case Fr.Fmt.Script of
            rsSuper: Shf := -Fr.Fmt.Size * 0.6;
            rsSub: Shf := Fr.Fmt.Size * 0.25;
          end;
          X := Tr.Left + Fr.X;
          Tw := Y + Ln.Top + (Ln.Baseline - Ln.Top) + Shf;
          if Rotated then
          begin
            RotPt(X, Tw, Tx, Ty);
            P.TextRot(Tx, Ty, Fr.Text, RichSpec(Fr.Fmt), Rot);
          end
          else
            P.Text(X, Tw, Fr.Text, RichSpec(Fr.Fmt));
        end;
      end;
    for I := 0 to High(Lines) do
    begin
      Tw := P.TextWidth(Lines[I], F);
      case HAlign of
        shaRight: X := Tr.Right - Tw;
        shaCenter: X := (Tr.Left + Tr.Right - Tw) / 2;
      else
        X := Tr.Left;
      end;
      if Lines[I] <> '' then
        if Rotated then
        begin
          RotPt(X, Y + Asc, Tx, Ty);
          P.TextRot(Tx, Ty, Lines[I], F, Rot);
        end
        else
          P.Text(X, Y + Asc, Lines[I], F);
      Y := Y + LH;
    end;
  finally
    P.PopClip;
    RT.Free;
    Ms.Free;
  end;
end;

{ ---------- xlsx ---------- }

function Hex6(AColor: TCsColor): string;
begin
  Result := IntToHex(AColor and $FF, 2) + IntToHex((AColor shr 8) and $FF, 2) + IntToHex((AColor shr 16) and $FF, 2);
end;

function FillXml(AColor: TCsColor; ATransp: Integer): string;
begin
  if AColor = CsClNone then Exit('<a:noFill/>');
  Result := '<a:solidFill><a:srgbClr val="' + Hex6(AColor) + '"';
  if ATransp > 0 then Result := Result + '><a:alpha val="' + IntToStr((100 - ATransp) * 1000) + '"/></a:srgbClr></a:solidFill>'
  else Result := Result + '/></a:solidFill>';
end;

function HeadName(AHead: TCsArrowHead): string;
begin
  case AHead of
    ahTriangle, ahDoubleTriangle: Result := 'triangle';
    ahOpen, ahDoubleOpen: Result := 'arrow';
    ahCircle, ahCircleOpen: Result := 'oval';
    ahDiamond, ahDiamondOpen, ahSquare, ahSquareOpen: Result := 'diamond';
  else
    Result := 'none';
  end;
end;

function LineXml(S: TCsShape): string;
var
  D: string;
begin
  if S.LineColor = CsClNone then Exit('<a:ln><a:noFill/></a:ln>');
  Result := '<a:ln w="' + IntToStr(Round(S.LineWidth * 12700)) + '">' + FillXml(S.LineColor, 0);
  case S.LineDash of
    pdDash: D := 'dash';
    pdDot: D := 'sysDot';
    pdDashDot: D := 'dashDot';
  else
    D := '';
  end;
  if D <> '' then Result := Result + '<a:prstDash val="' + D + '"/>';
  if S.HeadStart <> ahNone then Result := Result + '<a:headEnd type="' + HeadName(S.HeadStart) + '"/>';
  if S.HeadEnd <> ahNone then Result := Result + '<a:tailEnd type="' + HeadName(S.HeadEnd) + '"/>';
  Result := Result + '</a:ln>';
end;

function TextXml(S: TCsShape): string;
var
  Anc, Al, Run: string;
  Paras: TStringArray;
  I, J: Integer;
  Ins: string;
  RT: TCRichText;
  RF: TCRtFormat;
begin
  case S.VAlign of
    svaMiddle: Anc := 'ctr';
    svaBottom: Anc := 'b';
  else
    Anc := 't';
  end;
  case S.HAlign of
    shaCenter: Al := 'ctr';
    shaRight: Al := 'r';
  else
    Al := 'l';
  end;
  Ins := IntToStr(Round(S.Inset * 12700));
  Result := '<xdr:txBody><a:bodyPr vertOverflow="clip" horzOverflow="clip" wrap="square" lIns="' + Ins + '" tIns="' +
    IntToStr(Round(S.Inset * 6350)) + '" rIns="' + Ins + '" bIns="' + IntToStr(Round(S.Inset * 6350)) + '" anchor="' + Anc +
    '"/><a:lstStyle/>';
  if S.Rich <> '' then
  begin
    RT := TCRichText.Create;
    try
      RT.DefaultFormat := RichDefault(S);
      RT.Json := S.Rich;
      for I := 0 to RT.ParaCount - 1 do
      begin
        case RT.Para(I).Align of
          raCenter: Al := 'ctr';
          raRight: Al := 'r';
        else
          Al := 'l';
        end;
        Result := Result + '<a:p><a:pPr algn="' + Al + '"/>';
        for J := 0 to High(RT.Para(I).Runs) do
        begin
          RF := RT.Resolved(RT.Para(I).Runs[J].Fmt);
          Run := '<a:rPr lang="ja-JP" sz="' + IntToStr(Round(RF.Size * 100)) + '"';
          if RF.Bold = rtOn then Run := Run + ' b="1"';
          if RF.Italic = rtOn then Run := Run + ' i="1"';
          if RF.Underline = ruSingle then Run := Run + ' u="sng"' else if RF.Underline = ruDouble then Run := Run + ' u="dbl"';
          if RF.Strike = rtOn then Run := Run + ' strike="sngStrike"';
          if RF.Script = rsSuper then Run := Run + ' baseline="30000"' else if RF.Script = rsSub then Run := Run + ' baseline="-25000"';
          Run := Run + '>' + FillXml(RF.Color, 0);
          if RF.Name <> 'sans-serif' then
            Run := Run + '<a:latin typeface="' + CsXmlEsc(RF.Name) + '"/><a:ea typeface="' + CsXmlEsc(RF.Name) + '"/>';
          Run := Run + '</a:rPr>';
          Result := Result + '<a:r>' + Run + '<a:t>' + CsXmlEsc(RT.Para(I).Runs[J].Text) + '</a:t></a:r>';
        end;
        if Length(RT.Para(I).Runs) = 0 then
          Result := Result + '<a:endParaRPr lang="ja-JP" sz="' + IntToStr(Round(S.FontSize * 100)) + '"/>';
        Result := Result + '</a:p>';
      end;
    finally
      RT.Free;
    end;
    Exit(Result + '</xdr:txBody>');
  end;
  Paras := StringReplace(S.Text, #13, '', [rfReplaceAll]).Split([#10]);
  for I := 0 to High(Paras) do
  begin
    Run := '<a:rPr lang="ja-JP" sz="' + IntToStr(Round(S.FontSize * 100)) + '"';
    if S.Bold then Run := Run + ' b="1"';
    if S.Italic then Run := Run + ' i="1"';
    if S.Underline then Run := Run + ' u="sng"';
    Run := Run + '>' + FillXml(S.FontColor, 0);
    if S.FontName <> '' then
      Run := Run + '<a:latin typeface="' + CsXmlEsc(S.FontName) + '"/><a:ea typeface="' + CsXmlEsc(S.FontName) + '"/>';
    Run := Run + '</a:rPr>';
    Result := Result + '<a:p><a:pPr algn="' + Al + '"/>';
    if Paras[I] <> '' then Result := Result + '<a:r>' + Run + '<a:t>' + CsXmlEsc(Paras[I]) + '</a:t></a:r>'
    else Result := Result + '<a:endParaRPr lang="ja-JP" sz="' + IntToStr(Round(S.FontSize * 100)) + '"/>';
    Result := Result + '</a:p>';
  end;
  Result := Result + '</xdr:txBody>';
end;

{ 自由曲線の形（a:custGeom）。座標は、100000 × 100000 の格子（path の w・h）に直す }
function CustGeomXml(S: TCsShape): string;
var
  K: Integer;

  function Pt(AX, AY: Double): string;
  begin
    Result := '<a:pt x="' + IntToStr(Round(AX * 100000)) + '" y="' + IntToStr(Round(AY * 100000)) + '"/>';
  end;

begin
  Result := '<a:custGeom><a:avLst/><a:gdLst/><a:ahLst/><a:cxnLst/><a:rect l="0" t="0" r="r" b="b"/><a:pathLst><a:path w="100000" h="100000">';
  for K := 0 to High(S.Cust) do
    with S.Cust[K] do
      case Kind of
        pcMove: Result := Result + '<a:moveTo>' + Pt(X1, Y1) + '</a:moveTo>';
        pcLine: Result := Result + '<a:lnTo>' + Pt(X1, Y1) + '</a:lnTo>';
        pcCubic: Result := Result + '<a:cubicBezTo>' + Pt(X1, Y1) + Pt(X2, Y2) + Pt(X3, Y3) + '</a:cubicBezTo>';
      else
        Result := Result + '<a:close/>';
      end;
  Result := Result + '</a:path></a:pathLst></a:custGeom>';
end;

{ 調整値の並び（avLst）。既定のまま（Adj が空）なら、空の avLst }
function AvLstXml(S: TCsShape): string;
var
  GI, I: Integer;
begin
  Result := '<a:avLst/>';
  GI := CsGeomFind(S.GeomName);
  if (GI < 0) or (Length(S.Adj) = 0) then Exit;
  Result := '<a:avLst>';
  for I := 0 to Min(High(S.Adj), CsGeomAdjCount(GI) - 1) do
    Result := Result + '<a:gd name="' + CsGeomAdjName(GI, I) + '" fmla="val ' + IntToStr(Round(S.Adj[I])) + '"/>';
  Result := Result + '</a:avLst>';
end;

function GeomXml(S: TCsShape): string;
begin
  if S.Shape = skFreeform then Result := CustGeomXml(S)
  else Result := '<a:prstGeom prst="' + S.GeomName + '">' + AvLstXml(S) + '</a:prstGeom>';
end;

{ 図形・グループ 1 つの XML（アンカーなし。xdr:sp・xdr:cxnSp・xdr:grpSp）。OffX・OffY は、a:off（EMU。グループの中は、子の座標） }
function ShapeInnerXml(AObj: TCsObj; ACtx: TCsXlsxPartWriter; OffX, OffY: Int64): string;
var
  G: TCsGroup;
  K: Integer;
  S: TCsShape;
  Xf, Name, Cx, Prst: string;
  Id, SId: Integer;
begin
  Result := '';
  if AObj is TCsGroup then
  begin
    { グループ：xdr:grpSp。子は、子の座標（chOff=0・chExt=ChildW×ChildH）で。グループの回転は持たない }
    G := TCsGroup(AObj);
    Id := ACtx.ShapeId;
    Name := G.Name;
    if Name = '' then Name := 'Group ' + IntToStr(Id);
    Result := '<xdr:grpSp><xdr:nvGrpSpPr><xdr:cNvPr id="' + IntToStr(Id) + '" name="' + CsXmlEsc(Name) + '"/><xdr:cNvGrpSpPr/></xdr:nvGrpSpPr>' +
      '<xdr:grpSpPr><a:xfrm><a:off x="' + IntToStr(OffX) + '" y="' + IntToStr(OffY) + '"/><a:ext cx="' + IntToStr(Int64(G.Width) * 9525) +
      '" cy="' + IntToStr(Int64(G.Height) * 9525) + '"/><a:chOff x="0" y="0"/><a:chExt cx="' + IntToStr(Int64(G.ChildW) * 9525) +
      '" cy="' + IntToStr(Int64(G.ChildH) * 9525) + '"/></a:xfrm></xdr:grpSpPr>';
    for K := 0 to High(G.Children) do
      Result := Result + ShapeInnerXml(G.Children[K], ACtx, Int64(G.Children[K].DX) * 9525, Int64(G.Children[K].DY) * 9525);
    Result := Result + '</xdr:grpSp>';
    Exit;
  end;
  if not (AObj is TCsShape) then Exit;
  S := TCsShape(AObj);
  Name := S.Name;
  Id := ACtx.ShapeId;
  if Name = '' then Name := 'Shape ' + IntToStr(Id);
  Xf := '<a:xfrm';
  if S.Rot <> 0 then Xf := Xf + ' rot="' + IntToStr(Round(S.Rot * 60000) mod 21600000) + '"';
  if S.LineFlipH then Xf := Xf + ' flipH="1"';
  if S.LineUp then Xf := Xf + ' flipV="1"';
  Xf := Xf + '><a:off x="' + IntToStr(OffX) + '" y="' + IntToStr(OffY) + '"/><a:ext cx="' + IntToStr(Int64(S.Width) * 9525) + '" cy="' + IntToStr(Int64(S.Height) * 9525) +
    '"/></a:xfrm>';
  if S.IsLine then
  begin
    { くっつけ先（同じ図の中の名前の物）。接続点は、規格の並びで 0 から }
    Cx := '';
    SId := ACtx.ShapeIdOfName(S.StartName);
    if (SId > 0) and (S.StartSite > 0) then Cx := Cx + '<a:stCxn id="' + IntToStr(SId) + '" idx="' + IntToStr(S.StartSite - 1) + '"/>';
    SId := ACtx.ShapeIdOfName(S.EndName);
    if (SId > 0) and (S.EndSite > 0) then Cx := Cx + '<a:endCxn id="' + IntToStr(SId) + '" idx="' + IntToStr(S.EndSite - 1) + '"/>';
    if Cx <> '' then Cx := '<xdr:cNvCxnSpPr>' + Cx + '</xdr:cNvCxnSpPr>' else Cx := '<xdr:cNvCxnSpPr/>';
    case S.ConnKind of
      1: Prst := 'bentConnector3';
      2: Prst := 'curvedConnector3';
    else
      if Cx <> '<xdr:cNvCxnSpPr/>' then Prst := 'straightConnector1' else Prst := 'line';
    end;
    Result := '<xdr:cxnSp macro=""><xdr:nvCxnSpPr><xdr:cNvPr id="' + IntToStr(Id) + '" name="' +
      CsXmlEsc(Name) + '"/>' + Cx + '</xdr:nvCxnSpPr><xdr:spPr>' + Xf + '<a:prstGeom prst="' + Prst + '"><a:avLst/></a:prstGeom>' +
      LineXml(S) + '</xdr:spPr></xdr:cxnSp>';
  end
  else
  begin
    Result := '<xdr:sp macro="" textlink=""><xdr:nvSpPr><xdr:cNvPr id="' + IntToStr(Id) +
      '" name="' + CsXmlEsc(Name) + '"/><xdr:cNvSpPr';
    if S.Shape = skTextBox then Result := Result + ' txBox="1"';
    Result := Result + '/></xdr:nvSpPr><xdr:spPr>' + Xf + GeomXml(S) +
      FillXml(S.FillColor, S.FillTransparency) + LineXml(S) + '</xdr:spPr>';
    if (S.Text <> '') or (S.Shape = skTextBox) then
    begin
      if S.Text <> '' then Result := Result + TextXml(S)
      else Result := Result + '<xdr:txBody><a:bodyPr/><a:lstStyle/><a:p><a:endParaRPr lang="ja-JP"/></a:p></xdr:txBody>';
    end;
    Result := Result + '</xdr:sp>';
  end;
end;

function CsShapeXlsxWrite(AObj: TCsObj; ACtx: TCsXlsxPartWriter): string;
begin
  Result := ShapeInnerXml(AObj, ACtx, 0, 0);
  if Result <> '' then Result := CsXlsxAnchorBegin(AObj) + Result + CsXlsxAnchorEnd;
end;

{ a:srgbClr の色（BGR）。読めなければ False。alpha があれば ATransp に（%） }
function ReadColor(AParent: TDOMNode; out AColor: TCsColor; out ATransp: Integer): Boolean;
var
  Sf, C, A: TDOMElement;
  V: string;
  N: Integer;
begin
  Result := False;
  ATransp := 0;
  Sf := CsXmlChild(AParent, 'solidFill');
  if Sf = nil then Exit;
  C := CsXmlChild(Sf, 'srgbClr');
  if C = nil then Exit;
  V := CsXmlAttr(C, 'val');
  if Length(V) <> 6 then Exit;
  N := StrToIntDef('$' + V, -1);
  if N < 0 then Exit;
  AColor := TCsColor(((N shr 16) and $FF) or (N and $FF00) or ((N and $FF) shl 16));
  A := CsXmlChild(C, 'alpha');
  if A <> nil then ATransp := EnsureRange(100 - Round(StrToIntDef(CsXmlAttr(A, 'val'), 100000) / 1000), 0, 100);
  Result := True;
end;

function ReadHead(AElem: TDOMNode): TCsArrowHead;
var
  T: string;
begin
  Result := ahNone;
  if AElem = nil then Exit;
  T := CsXmlAttr(AElem, 'type', 'none');
  if (T = 'triangle') or (T = 'stealth') then Result := ahTriangle
  else if T = 'arrow' then Result := ahOpen
  else if T = 'oval' then Result := ahCircle
  else if T = 'diamond' then Result := ahDiamond;
end;

{ xdr:sp・xdr:cxnSp 1 つから、図形の JSON（位置は入れない）。読めなければ nil }
function ReadShapeJson(Sp: TDOMElement; IsCxn: Boolean; ACtx: TCsXlsxPartReader): TJSONObject;
var
  Nv, Cnv, SpPr, Geom, Ln, Xf, Body, BP, Par, Pp, T, Fnt, Lk, CG: TDOMElement;
  N, X: TDOMNode;
  Prst, Txt, V: string;
  S: TCsShape;
  C: TCsColor;
  Tp: Integer;
  First, GotFont, Got, Uniform: Boolean;
  GI, J: Integer;
  Tt: TDOMElement;
  Runs: array of record Para: Integer; Text: string; Fmt: TCRtFormat; end;
  PAl: array of TCRtAlign;
  RunN, ParN: Integer;
  Js, PO, RO: TJSONObject;
  PArr, RArr: TJSONArray;

  procedure NewPar(const AAlgn: string);
  begin
    SetLength(PAl, ParN + 1);
    if AAlgn = 'ctr' then PAl[ParN] := raCenter else if AAlgn = 'r' then PAl[ParN] := raRight else PAl[ParN] := raLeft;
    Inc(ParN);
  end;

  procedure AddRun(const AText: string; const AFmt: TCRtFormat);
  begin
    SetLength(Runs, RunN + 1);
    Runs[RunN].Para := ParN - 1;
    Runs[RunN].Text := AText;
    Runs[RunN].Fmt := AFmt;
    Inc(RunN);
  end;

  { a:rPr から、まとまりの書式（書いていない項目は、「なし」の値。大きさ・色・フォントは、なければ指定なし） }
  function RunFmt(ARp: TDOMElement): TCRtFormat;
  var
    Cc: TCsColor;
    Tq: Integer;
    Uu, Bl: string;
    Fn: TDOMElement;
  begin
    Result := CRtNoFormat;
    Result.Bold := rtOff;
    Result.Italic := rtOff;
    Result.Strike := rtOff;
    Result.Underline := ruNone;
    Result.Script := rsNormal;
    if ARp = nil then Exit;
    Uu := CsXmlAttr(ARp, 'sz');
    if Uu <> '' then Result.Size := Max(1, StrToIntDef(Uu, 1100) / 100);
    if CsXmlAttr(ARp, 'b') = '1' then Result.Bold := rtOn;
    if CsXmlAttr(ARp, 'i') = '1' then Result.Italic := rtOn;
    Uu := CsXmlAttr(ARp, 'u');
    if Uu = 'dbl' then Result.Underline := ruDouble else if (Uu <> '') and (Uu <> 'none') then Result.Underline := ruSingle;
    Uu := CsXmlAttr(ARp, 'strike');
    if (Uu <> '') and (Uu <> 'noStrike') then Result.Strike := rtOn;
    Bl := CsXmlAttr(ARp, 'baseline');
    if Bl <> '' then
      if StrToIntDef(Bl, 0) > 0 then Result.Script := rsSuper else if StrToIntDef(Bl, 0) < 0 then Result.Script := rsSub;
    if ReadColor(ARp, Cc, Tq) then begin Result.HasColor := True; Result.Color := Cc; end;
    Fn := CsXmlChild(ARp, 'latin');
    Uu := CsXmlAttr(Fn, 'typeface');
    if (Uu <> '') and (Uu[1] <> '+') then Result.Name := Uu;
  end;

  procedure Skip(const AItem: string);
  begin
    if ACtx <> nil then ACtx.Skipped(AItem);
  end;

  { a:custGeom の a:pathLst を、割合の座標の Cust にする。path ごとの w・h（なければ、点の最大値）で割る。
    arcTo は直線に近づける（報告する）。quadBezTo は 3 次に直す }
  procedure ReadCust(AShape: TCsShape; AGeom: TDOMElement);
  var
    PL, PA, Q, PT: TDOMNode;
    Pw, Ph, MaxX, MaxY, CurX, CurY, A1, A2, A3, A4, A5, A6: Double;
    Lbl: string;
    Pts: array of TCsPointF;
    Arc: Boolean;
    JJ: Integer;

    function Num(E: TDOMNode; const AName: string): Double;
    begin
      Result := StrToFloatDef(CsXmlAttr(E, AName, '0'), 0);
    end;

    procedure ReadPts(ACmd: TDOMNode);
    var
      Z: TDOMNode;
    begin
      Pts := nil;
      Z := ACmd.FirstChild;
      while Z <> nil do
      begin
        if (Z.NodeType = ELEMENT_NODE) and (CsXmlLocal(Z) = 'pt') then
        begin
          SetLength(Pts, Length(Pts) + 1);
          Pts[High(Pts)] := CsPointF(Num(Z, 'x'), Num(Z, 'y'));
        end;
        Z := Z.NextSibling;
      end;
    end;

    procedure Put(AKind: TCsPathCmdKind; Q1, R1, Q2, R2, Q3, R3: Double);
    var
      K: Integer;
    begin
      SetLength(AShape.Cust, Length(AShape.Cust) + 1);
      K := High(AShape.Cust);
      AShape.Cust[K].Kind := AKind;
      AShape.Cust[K].X1 := EnsureRange(Q1 / Pw, -4, 5); AShape.Cust[K].Y1 := EnsureRange(R1 / Ph, -4, 5);
      AShape.Cust[K].X2 := EnsureRange(Q2 / Pw, -4, 5); AShape.Cust[K].Y2 := EnsureRange(R2 / Ph, -4, 5);
      AShape.Cust[K].X3 := EnsureRange(Q3 / Pw, -4, 5); AShape.Cust[K].Y3 := EnsureRange(R3 / Ph, -4, 5);
    end;

  begin
    AShape.Cust := nil;
    Arc := False;
    PL := CsXmlChild(AGeom, 'pathLst');
    if PL = nil then Exit;
    PA := PL.FirstChild;
    while PA <> nil do
    begin
      if (PA.NodeType = ELEMENT_NODE) and (CsXmlLocal(PA) = 'path') then
      begin
        Pw := Num(PA, 'w'); Ph := Num(PA, 'h');
        if (Pw <= 0) or (Ph <= 0) then
        begin
          { w・h がないとき：点の最大値 }
          MaxX := 1; MaxY := 1;
          Q := PA.FirstChild;
          while Q <> nil do
          begin
            if Q.NodeType = ELEMENT_NODE then
            begin
              ReadPts(Q);
              for JJ := 0 to High(Pts) do begin MaxX := Max(MaxX, Pts[JJ].X); MaxY := Max(MaxY, Pts[JJ].Y); end;
            end;
            Q := Q.NextSibling;
          end;
          if Pw <= 0 then Pw := MaxX;
          if Ph <= 0 then Ph := MaxY;
        end;
        CurX := 0; CurY := 0;
        Q := PA.FirstChild;
        while Q <> nil do
        begin
          if Q.NodeType = ELEMENT_NODE then
          begin
            Lbl := CsXmlLocal(Q);
            ReadPts(Q);
            if (Lbl = 'moveTo') and (Length(Pts) >= 1) then
            begin
              Put(pcMove, Pts[0].X, Pts[0].Y, 0, 0, 0, 0); CurX := Pts[0].X; CurY := Pts[0].Y;
            end
            else if (Lbl = 'lnTo') and (Length(Pts) >= 1) then
            begin
              Put(pcLine, Pts[0].X, Pts[0].Y, 0, 0, 0, 0); CurX := Pts[0].X; CurY := Pts[0].Y;
            end
            else if (Lbl = 'cubicBezTo') and (Length(Pts) >= 3) then
            begin
              Put(pcCubic, Pts[0].X, Pts[0].Y, Pts[1].X, Pts[1].Y, Pts[2].X, Pts[2].Y); CurX := Pts[2].X; CurY := Pts[2].Y;
            end
            else if (Lbl = 'quadBezTo') and (Length(Pts) >= 2) then
            begin
              { 2 次 → 3 次：制御点は、端から 2/3 }
              A1 := CurX + 2 / 3 * (Pts[0].X - CurX); A2 := CurY + 2 / 3 * (Pts[0].Y - CurY);
              A3 := Pts[1].X + 2 / 3 * (Pts[0].X - Pts[1].X); A4 := Pts[1].Y + 2 / 3 * (Pts[0].Y - Pts[1].Y);
              A5 := Pts[1].X; A6 := Pts[1].Y;
              Put(pcCubic, A1, A2, A3, A4, A5, A6); CurX := A5; CurY := A6;
            end
            else if Lbl = 'close' then Put(pcClose, 0, 0, 0, 0, 0, 0)
            else if Lbl = 'arcTo' then Arc := True;
          end;
          Q := Q.NextSibling;
        end;
      end;
      PA := PA.NextSibling;
    end;
    if Arc then Skip('自由曲線の円弧（直線にした）');
  end;

  procedure ReadRun(ARp: TDOMElement);
  begin
    if ARp = nil then Exit;
    V := CsXmlAttr(ARp, 'sz');
    if V <> '' then S.FontSize := Max(1, StrToIntDef(V, 1100) / 100);
    S.Bold := CsXmlAttr(ARp, 'b') = '1';
    S.Italic := CsXmlAttr(ARp, 'i') = '1';
    S.Underline := (CsXmlAttr(ARp, 'u') <> '') and (CsXmlAttr(ARp, 'u') <> 'none');
    if ReadColor(ARp, C, Tp) then S.FontColor := C;
    Fnt := CsXmlChild(ARp, 'latin');
    V := CsXmlAttr(Fnt, 'typeface');
    if (V <> '') and (V[1] <> '+') then S.FontName := V;
  end;

begin
  Result := nil;
  if Sp = nil then Exit;
  SpPr := CsXmlChild(Sp, 'spPr');
  if SpPr = nil then Exit;
  Geom := CsXmlChild(SpPr, 'prstGeom');
  Prst := CsXmlAttr(Geom, 'prst', 'rect');
  Cnv := nil;
  if IsCxn then Nv := CsXmlChild(Sp, 'nvCxnSpPr') else Nv := CsXmlChild(Sp, 'nvSpPr');
  if Nv <> nil then Cnv := CsXmlChild(Nv, 'cNvPr');
  S := TCsShape.Create;
  try
    { 形：今までの形と同じ名前ならその形。それ以外のプリセットは、名前を持つ skPreset。線は skLine。知らない形は、四角にして報告 }
    S.SetShape(skRect);
    CG := CsXmlChild(SpPr, 'custGeom');
    if (CG <> nil) and not IsCxn then
    begin
      { 自由曲線（G5） }
      S.SetShape(skFreeform);
      ReadCust(S, CG);
      if Length(S.Cust) = 0 then begin S.SetShape(skRect); Skip('図形の形（自由曲線。四角にした）'); end;
    end
    else if IsCxn or (Prst = 'line') or (Prst = 'straightConnector1') then
    begin
      S.SetShape(skLine);
      { 折れ線・曲線のコネクター（bentConnector2〜5・curvedConnector2〜5）は、3 の形に近づけて読む }
      if Copy(Prst, 1, 13) = 'bentConnector' then S.ConnKind := 1
      else if Copy(Prst, 1, 15) = 'curvedConnector' then S.ConnKind := 2;
    end
    else if not S.SetPreset(Prst) then
    begin
      S.SetShape(skRect);
      Skip('図形の形（' + Prst + '。四角にした）');
    end;
    if (S.Shape = skRect) and (Nv <> nil) and (CsXmlAttr(CsXmlChild(Nv, 'cNvSpPr'), 'txBox') = '1') then S.SetShape(skTextBox);
    S.Name := CsXmlAttr(Cnv, 'name');
    Xf := CsXmlChild(SpPr, 'xfrm');
    if (Xf <> nil) and (CsXmlAttr(Xf, 'flipV') = '1') then S.LineUp := True;
    if (Xf <> nil) and (CsXmlAttr(Xf, 'flipH') = '1') then S.LineFlipH := True;
    if Xf <> nil then S.Rot := StrToIntDef(CsXmlAttr(Xf, 'rot', '0'), 0) / 60000;
    { 調整値（a:avLst の a:gd。fmla は "val 数"）。名前の番号に入れる }
    if (Geom <> nil) and (CsXmlChild(Geom, 'avLst') <> nil) and (S.Shape <> skLine) and (S.Shape <> skArrowLine) then
    begin
      GI := CsGeomFind(S.GeomName);
      if GI >= 0 then
      begin
        SetLength(S.Adj, CsGeomAdjCount(GI));
        for J := 0 to High(S.Adj) do S.Adj[J] := CsGeomAdjDefault(GI, J);
        X := CsXmlChild(Geom, 'avLst').FirstChild;
        Got := False;
        while X <> nil do
        begin
          if (X.NodeType = ELEMENT_NODE) and (CsXmlLocal(X) = 'gd') then
          begin
            V := CsXmlAttr(TDOMElement(X), 'fmla');
            if Copy(V, 1, 4) = 'val ' then
              for J := 0 to High(S.Adj) do
                if CsGeomAdjName(GI, J) = CsXmlAttr(TDOMElement(X), 'name') then
                begin
                  S.Adj[J] := StrToIntDef(Trim(Copy(V, 5, MaxInt)), Round(S.Adj[J]));
                  Got := True;
                end;
          end;
          X := X.NextSibling;
        end;
        if not Got then S.Adj := nil;
      end;
    end;
    { 持てないものは、読み取って捨てて、報告する }
    if (CsXmlChild(SpPr, 'gradFill') <> nil) or (CsXmlChild(SpPr, 'pattFill') <> nil) or (CsXmlChild(SpPr, 'blipFill') <> nil) then
      Skip('図形のグラデーション・模様・画像の塗り（既定の色）');
    { 塗り }
    if CsXmlChild(SpPr, 'noFill') <> nil then S.FillColor := CsClNone
    else if ReadColor(SpPr, C, Tp) then
    begin
      S.FillColor := C;
      S.FillTransparency := Tp;
    end;
    { 線 }
    Ln := CsXmlChild(SpPr, 'ln');
    if (CsXmlChild(SpPr, 'solidFill') <> nil) and (CsXmlChild(CsXmlChild(SpPr, 'solidFill'), 'srgbClr') = nil) or
      (Ln <> nil) and (CsXmlChild(Ln, 'solidFill') <> nil) and (CsXmlChild(CsXmlChild(Ln, 'solidFill'), 'srgbClr') = nil) then
      Skip('図形のテーマの色（既定の色）');
    if Ln <> nil then
    begin
      if CsXmlChild(Ln, 'noFill') <> nil then S.LineColor := CsClNone
      else if ReadColor(Ln, C, Tp) then S.LineColor := C;
      V := CsXmlAttr(Ln, 'w');
      if V <> '' then S.LineWidth := Max(0.25, StrToIntDef(V, 19050) / 12700);
      V := CsXmlAttr(CsXmlChild(Ln, 'prstDash'), 'val', 'solid');
      if (V = 'dash') or (V = 'lgDash') or (V = 'sysDash') then S.LineDash := pdDash
      else if (V = 'dot') or (V = 'sysDot') then S.LineDash := pdDot
      else if (V = 'dashDot') or (V = 'lgDashDot') or (V = 'sysDashDot') or (V = 'lgDashDotDot') or (V = 'sysDashDotDot') then
        S.LineDash := pdDashDot
      else if V = 'solid' then S.LineDash := pdSolid;
      S.HeadStart := ReadHead(CsXmlChild(Ln, 'headEnd'));
      S.HeadEnd := ReadHead(CsXmlChild(Ln, 'tailEnd'));
    end;
    if S.IsLine then
    begin
      if (S.HeadStart <> ahNone) or (S.HeadEnd <> ahNone) then S.Shape := skArrowLine else S.Shape := skLine;
    end;
    { 文字 }
    Body := CsXmlChild(Sp, 'txBody');
    if (Body <> nil) and not IsCxn then
    begin
      BP := CsXmlChild(Body, 'bodyPr');
      V := CsXmlAttr(BP, 'anchor', 't');
      if V = 'ctr' then S.VAlign := svaMiddle else if V = 'b' then S.VAlign := svaBottom else if BP <> nil then S.VAlign := svaTop;
      V := CsXmlAttr(BP, 'lIns');
      if V <> '' then S.Inset := Max(0, StrToIntDef(V, 91440) / 12700);
      First := True;
      GotFont := False;
      RunN := 0;
      ParN := 0;
      N := Body.FirstChild;
      while N <> nil do
      begin
        if (N.NodeType = ELEMENT_NODE) and (CsXmlLocal(N) = 'p') then
        begin
          Par := TDOMElement(N);
          Pp := CsXmlChild(Par, 'pPr');
          NewPar(CsXmlAttr(Pp, 'algn'));
          if First and (Pp <> nil) then
          begin
            V := CsXmlAttr(Pp, 'algn');
            if V = 'ctr' then S.HAlign := shaCenter else if V = 'r' then S.HAlign := shaRight else if V <> '' then S.HAlign := shaLeft;
          end;
          X := Par.FirstChild;
          while X <> nil do
          begin
            if X.NodeType = ELEMENT_NODE then
            begin
              if CsXmlLocal(X) = 'r' then
              begin
                T := CsXmlChild(X, 'rPr');
                if not GotFont then
                begin
                  ReadRun(T);
                  GotFont := True;
                end;
                Tt := CsXmlChild(X, 't');
                if Tt <> nil then AddRun(UTF16ToUTF8(Tt.TextContent), RunFmt(T));
              end
              else if CsXmlLocal(X) = 'br' then NewPar(CsXmlAttr(Pp, 'algn'));
            end;
            X := X.NextSibling;
          end;
          First := False;
        end;
        N := N.NextSibling;
      end;
      { 平文（段落は #10）。書式が全部同じで、配置も同じなら、今まで通り、図形の文字の書式にする。違えば、書式付きにする }
      Txt := '';
      for J := 0 to ParN - 1 do
      begin
        if J > 0 then Txt := Txt + #10;
        for GI := 0 to RunN - 1 do
          if Runs[GI].Para = J then Txt := Txt + Runs[GI].Text;
      end;
      S.Text := Txt;
      Uniform := True;
      for GI := 1 to RunN - 1 do
        if not CRtSameFormat(Runs[GI].Fmt, Runs[0].Fmt) then Uniform := False;
      for J := 1 to ParN - 1 do
        if PAl[J] <> PAl[0] then Uniform := False;
      if (RunN > 0) and not Uniform then
      begin
        Js := TJSONObject.Create;
        try
          PArr := TJSONArray.Create;
          for J := 0 to ParN - 1 do
          begin
            PO := TJSONObject.Create;
            if PAl[J] <> raLeft then PO.Add('a', Ord(PAl[J]));
            RArr := TJSONArray.Create;
            for GI := 0 to RunN - 1 do
              if Runs[GI].Para = J then
              begin
                RO := TJSONObject.Create;
                RO.Add('t', Runs[GI].Text);
                with Runs[GI].Fmt do
                begin
                  if Name <> '' then RO.Add('f', Name);
                  if Size > 0 then RO.Add('z', Size);
                  if Bold <> rtUnset then RO.Add('b', Ord(Bold) - 1);
                  if Italic <> rtUnset then RO.Add('i', Ord(Italic) - 1);
                  if Underline <> ruUnset then RO.Add('u', Ord(Underline) - 1);
                  if Strike <> rtUnset then RO.Add('s', Ord(Strike) - 1);
                  if Script <> rsUnset then RO.Add('sc', Ord(Script) - 1);
                  if HasColor then RO.Add('c', Color);
                end;
                RArr.Add(RO);
              end;
            PO.Add('r', RArr);
            PArr.Add(PO);
          end;
          Js.Add('paras', PArr);
          S.SetRich(Js.AsJSON);
        finally
          Js.Free;
        end;
      end;
    end;
    Result := TJSONObject.Create;
    try
      Result.Add('kind', 'shape');
      if S.Name <> '' then Result.Add('name', S.Name);
      S.DoSave(Result);
      { つなぎ：自分の番号と、くっつけ先の番号・接続点（0 から）。シートを読んだあと、本体が、名前と接続点に直す }
      Result.Add('xid', StrToIntDef(CsXmlAttr(Cnv, 'id'), 0));
      if IsCxn and (Nv <> nil) then
      begin
        Lk := CsXmlChild(CsXmlChild(Nv, 'cNvCxnSpPr'), 'stCxn');
        if Lk <> nil then begin Result.Add('sXid', StrToIntDef(CsXmlAttr(Lk, 'id'), 0)); Result.Add('sXidx', StrToIntDef(CsXmlAttr(Lk, 'idx'), 0)); end;
        Lk := CsXmlChild(CsXmlChild(Nv, 'cNvCxnSpPr'), 'endCxn');
        if Lk <> nil then begin Result.Add('eXid', StrToIntDef(CsXmlAttr(Lk, 'id'), 0)); Result.Add('eXidx', StrToIntDef(CsXmlAttr(Lk, 'idx'), 0)); end;
      end;
    except
      Result.Free;
      raise;
    end;
  finally
    S.Free;
  end;
end;

{ xfrm の ext・off（EMU）を点に直して JSON に（グループの子の位置・大きさ。chOff を引く） }
procedure ChildPosToJson(AEl: TDOMElement; AXfrm: TDOMElement; AChOffX, AChOffY: Int64; AJson: TJSONObject);
var
  Off, Ext: TDOMElement;
  X, Y, W, H: Int64;
begin
  X := 0; Y := 0; W := 100; H := 60;
  if AXfrm <> nil then
  begin
    Off := CsXmlChild(AXfrm, 'off');
    Ext := CsXmlChild(AXfrm, 'ext');
    if Off <> nil then begin X := Round(StrToInt64Def(CsXmlAttr(Off, 'x'), 0) / 9525); Y := Round(StrToInt64Def(CsXmlAttr(Off, 'y'), 0) / 9525); end;
    if Ext <> nil then begin W := Round(StrToInt64Def(CsXmlAttr(Ext, 'cx'), 0) / 9525); H := Round(StrToInt64Def(CsXmlAttr(Ext, 'cy'), 0) / 9525); end;
  end;
  AJson.Add('col', 0);
  AJson.Add('row', 0);
  AJson.Add('dx', Max(0, X - AChOffX));
  AJson.Add('dy', Max(0, Y - AChOffY));
  AJson.Add('w', Max(1, W));
  AJson.Add('h', Max(1, H));
end;

{ xdr:grpSp 1 つから、グループの JSON（位置は入れない。子は、子の座標）。グループの回転・グラフ・画像の子は、捨てて報告する }
function ReadGroupJson(AGrp: TDOMElement; ACtx: TCsXlsxPartReader): TJSONObject;
var
  Xf, Ch, Co: TDOMElement;
  Arr: TJSONArray;
  N: TDOMNode;
  CJ: TJSONObject;
  Ln: string;
  ChX, ChY, CW, CH2: Int64;
begin
  Result := TJSONObject.Create;
  try
    Xf := CsXmlChild(CsXmlChild(AGrp, 'grpSpPr'), 'xfrm');
    Co := CsXmlChild(Xf, 'chOff');
    Ch := CsXmlChild(Xf, 'chExt');
    ChX := 0; ChY := 0;
    if Co <> nil then begin ChX := Round(StrToInt64Def(CsXmlAttr(Co, 'x'), 0) / 9525); ChY := Round(StrToInt64Def(CsXmlAttr(Co, 'y'), 0) / 9525); end;
    CW := 0; CH2 := 0;
    if Ch <> nil then begin CW := Round(StrToInt64Def(CsXmlAttr(Ch, 'cx'), 0) / 9525); CH2 := Round(StrToInt64Def(CsXmlAttr(Ch, 'cy'), 0) / 9525); end;
    if (Xf <> nil) and (StrToIntDef(CsXmlAttr(Xf, 'rot', '0'), 0) <> 0) and (ACtx <> nil) then ACtx.Skipped('グループの回転（回さない）');
    Result.Add('kind', 'group');
    Result.Add('name', CsXmlAttr(CsXmlChild(CsXmlChild(AGrp, 'nvGrpSpPr'), 'cNvPr'), 'name'));
    Arr := TJSONArray.Create;
    N := AGrp.FirstChild;
    while N <> nil do
    begin
      if N.NodeType = ELEMENT_NODE then
      begin
        Ln := CsXmlLocal(N);
        CJ := nil;
        if Ln = 'sp' then CJ := ReadShapeJson(TDOMElement(N), False, ACtx)
        else if Ln = 'cxnSp' then CJ := ReadShapeJson(TDOMElement(N), True, ACtx)
        else if Ln = 'grpSp' then CJ := ReadGroupJson(TDOMElement(N), ACtx)
        else if (Ln = 'pic') or (Ln = 'graphicFrame') then
        begin
          if ACtx <> nil then ACtx.Skipped('グループの中の画像・グラフ（グループに入れられない）');
        end;
        if CJ <> nil then
        begin
          if Ln = 'sp' then ChildPosToJson(TDOMElement(N), CsXmlChild(CsXmlChild(TDOMElement(N), 'spPr'), 'xfrm'), ChX, ChY, CJ)
          else if Ln = 'cxnSp' then ChildPosToJson(TDOMElement(N), CsXmlChild(CsXmlChild(TDOMElement(N), 'spPr'), 'xfrm'), ChX, ChY, CJ)
          else ChildPosToJson(TDOMElement(N), CsXmlChild(CsXmlChild(TDOMElement(N), 'grpSpPr'), 'xfrm'), ChX, ChY, CJ);
          Arr.Add(CJ);
        end;
      end;
      N := N.NextSibling;
    end;
    Result.Add('children', Arr);
    Result.Add('cw', Max(1, CW));
    Result.Add('ch', Max(1, CH2));
  except
    Result.Free;
    raise;
  end;
end;

function CsShapeXlsxRead(AAnchor: TDOMNode; ACtx: TCsXlsxPartReader): TJSONObject;
var
  Sp, G: TDOMElement;
begin
  Result := nil;
  G := CsXmlChild(AAnchor, 'grpSp');
  if G <> nil then
  begin
    Result := ReadGroupJson(G, ACtx);
    CsXlsxAnchorToJson(AAnchor, Result);
    Exit;
  end;
  Sp := CsXmlChild(AAnchor, 'sp');
  if Sp <> nil then Result := ReadShapeJson(Sp, False, ACtx)
  else
  begin
    Sp := CsXmlChild(AAnchor, 'cxnSp');
    if Sp <> nil then Result := ReadShapeJson(Sp, True, ACtx);
  end;
  if Result <> nil then CsXlsxAnchorToJson(AAnchor, Result);
end;

{ ---------- グループ（G4） ---------- }

constructor TCsGroup.Create;
begin
  inherited Create;
  Kind := 'group';
  ChildW := Width;
  ChildH := Height;
end;

destructor TCsGroup.Destroy;
begin
  Clear;
  inherited Destroy;
end;

procedure TCsGroup.Clear;
var
  I: Integer;
begin
  for I := 0 to High(Children) do Children[I].Free;
  Children := nil;
end;

procedure TCsGroup.AddChild(AObj: TCsObj);
begin
  SetLength(Children, Length(Children) + 1);
  Children[High(Children)] := AObj;
end;

function TCsGroup.ChildCount: Integer;
begin
  Result := Length(Children);
end;

procedure TCsGroup.ChildBox(AIndex: Integer; out X, Y, W, H: Double);
var
  Sx, Sy: Double;
begin
  if ChildW > 0 then Sx := Width / ChildW else Sx := 1;
  if ChildH > 0 then Sy := Height / ChildH else Sy := 1;
  X := Children[AIndex].DX * Sx;
  Y := Children[AIndex].DY * Sy;
  W := Children[AIndex].Width * Sx;
  H := Children[AIndex].Height * Sy;
end;

function TCsGroup.XlsxIdCount: Integer;
var
  I: Integer;
begin
  Result := 1;
  for I := 0 to High(Children) do Inc(Result, Children[I].XlsxIdCount);
end;

function TCsGroup.IsGroup: Boolean;
begin
  Result := True;
end;

function TCsGroup.UngroupChildren(out AChildren: TCsObjs): Boolean;
var
  I: Integer;
  X, Y, W, H: Double;
  C: TCsObj;
begin
  AChildren := nil;
  SetLength(AChildren, Length(Children));
  for I := 0 to High(Children) do
  begin
    ChildBox(I, X, Y, W, H);
    C := Children[I].Clone;
    C.Col := 0; C.Row := 0;
    C.DX := Round(X); C.DY := Round(Y);
    C.Width := Max(1, Round(W)); C.Height := Max(1, Round(H));
    AChildren[I] := C;
  end;
  Result := Length(AChildren) > 0;
end;

procedure TCsGroup.DoSave(AObj: TJSONObject);
var
  Arr: TJSONArray;
  O: TJSONObject;
  I: Integer;
begin
  AObj.Add('cw', ChildW);
  AObj.Add('ch', ChildH);
  Arr := TJSONArray.Create;
  for I := 0 to High(Children) do
  begin
    O := TJSONObject.Create;
    Children[I].SaveJson(O);
    Arr.Add(O);
  end;
  AObj.Add('children', Arr);
end;

procedure TCsGroup.DoLoad(AObj: TJSONObject);
var
  Arr: TJSONArray;
  I: Integer;
  C: TCsObj;
begin
  Clear;
  ChildW := Max(1, AObj.Get('cw', Width));
  ChildH := Max(1, AObj.Get('ch', Height));
  Arr := AObj.Find('children', jtArray) as TJSONArray;
  if Arr = nil then Exit;
  for I := 0 to Arr.Count - 1 do
    if Arr[I] is TJSONObject then
    begin
      C := CsObjFromJson(TJSONObject(Arr[I]));
      AddChild(C);
    end;
end;

procedure TCsGroup.Paint(P: TCsPainter; const R: TCsRectF; ABook: TCsWorkbook);
var
  I: Integer;
  X, Y, W, H, K: Double;
begin
  K := 0.75;                              // 画素 → ポイント
  for I := 0 to High(Children) do
  begin
    ChildBox(I, X, Y, W, H);
    try
      Children[I].Paint(P, CsRectF(R.Left + X * K, R.Top + Y * K, R.Left + (X + W) * K, R.Top + (Y + H) * K), ABook);
    except
      { 描けない子は、描かない }
    end;
  end;
end;

function TCsGroup.AcceptsFormat: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Children) do
    if Children[I].AcceptsFormat then Exit(True);
end;

function TCsGroup.FormatStyle: TCsStyle;
var
  I: Integer;
begin
  for I := 0 to High(Children) do
    if Children[I].AcceptsFormat then Exit(Children[I].FormatStyle);
  Result := inherited FormatStyle;
end;

function TCsGroup.ApplyFormat(const APatch: TCsStylePatch): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to High(Children) do
    if Children[I].AcceptsFormat and Children[I].ApplyFormat(APatch) then Result := True;
end;


{ グループにする作り手：図形・線・グループだけ（グラフ・画像は入れない）。線のくっつけは外す（グループの中の名前を、外から引かないため） }
function MakeGroup(const AChildren: TCsObjs): TCsObj;
var
  I: Integer;
  G: TCsGroup;
  X0, Y0, X1, Y1: Integer;
begin
  Result := nil;
  if Length(AChildren) = 0 then Exit;
  for I := 0 to High(AChildren) do
    if not ((AChildren[I] is TCsShape) or (AChildren[I] is TCsGroup)) then Exit;
  X0 := AChildren[0].DX; Y0 := AChildren[0].DY;
  X1 := X0 + AChildren[0].Width; Y1 := Y0 + AChildren[0].Height;
  for I := 1 to High(AChildren) do
  begin
    X0 := Min(X0, AChildren[I].DX);
    Y0 := Min(Y0, AChildren[I].DY);
    X1 := Max(X1, AChildren[I].DX + AChildren[I].Width);
    Y1 := Max(Y1, AChildren[I].DY + AChildren[I].Height);
  end;
  G := TCsGroup.Create;
  G.DX := X0; G.DY := Y0;
  G.Width := Max(1, X1 - X0); G.Height := Max(1, Y1 - Y0);
  G.ChildW := G.Width; G.ChildH := G.Height;
  for I := 0 to High(AChildren) do
  begin
    AChildren[I].Col := 0; AChildren[I].Row := 0;
    AChildren[I].DX := AChildren[I].DX - X0;
    AChildren[I].DY := AChildren[I].DY - Y0;
    if AChildren[I].IsLineObj then begin AChildren[I].SetEndLink(0, '', 0); AChildren[I].SetEndLink(1, '', 0); end;
    G.AddChild(AChildren[I]);
  end;
  Result := G;
end;

initialization
  CsRegisterGroupMaker(@MakeGroup);
  CsRegisterObjKind('shape', TCsShape);
  CsRegisterObjKind('group', TCsGroup);
  CsRegisterXlsxObj('shape', @CsShapeXlsxRead, @CsShapeXlsxWrite);
  CsRegisterXlsxObj('group', nil, @CsShapeXlsxWrite);

end.
