{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPaint
  描く先（設計書 TCsheet_Extension_Design.md 3.1）。画面・印刷プレビュー・PDF に、同じ描き方のコードで描くための、抽象のクラス。
  座標の単位はポイント（1/72 インチ）の小数。描く場所の左上が (0, 0)、右と下が正。
  実装は、画面に描く TCsLclPainter（cxgrid の uCsPaintLcl）と、PDF に描くもの（印刷のパッケージ）。
  LCL を使わない（FCL・LazUtils だけ）。 }
unit uCsPaint;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, GraphType;

type
  TCsPointF = record
    X, Y: Double;
  end;

  TCsRectF = record
    Left, Top, Right, Bottom: Double;
  end;

  { 線の種類 }
  TCsPenDash = (pdSolid, pdDash, pdDot, pdDashDot);
  { 線の端の矢じり }
  TCsArrowHead = (ahNone, ahTriangle, ahOpen,
    ahDoubleTriangle, ahDoubleOpen,                  // 矢じりを 2 つ重ねる（＞＞）
    ahCircle, ahCircleOpen,                          // 丸（●・○）。Open は白抜き
    ahDiamond, ahDiamondOpen,                        // ひし形（◆・◇）
    ahSquare, ahSquareOpen);                         // 四角（■・□）

  { 線。Color が clNone（$1FFFFFFF）なら、線を描かない }
  TCsPen = record
    Color: TGraphicsColor;
    Width: Double;                 // 太さ（ポイント）
    Dash: TCsPenDash;
    HeadStart, HeadEnd: TCsArrowHead;
  end;

  { 文字のフォント }
  TCsFontSpec = record
    Name: string;
    Size: Double;                  // 大きさ（ポイント）
    Bold, Italic, Underline, StrikeOut: Boolean;
    Color: TGraphicsColor;
  end;

  { 線の並びの命令。曲線は 3 次のベジェ曲線（制御点 2 つと終点）だけ。円弧・2 次の曲線は、使う側が 3 次に直して渡す }
  TCsPathCmdKind = (pcMove, pcLine, pcCubic, pcClose);
  TCsPathCmd = record
    Kind: TCsPathCmdKind;
    X1, Y1: Double;                // pcMove・pcLine：点。pcCubic：1 つ目の制御点
    X2, Y2: Double;                // pcCubic：2 つ目の制御点
    X3, Y3: Double;                // pcCubic：終点
  end;
  TCsPathCmds = array of TCsPathCmd;

  { 描く先 }
  TCsPainter = class
  public
    { 塗りつぶした四角（線なし）。AColor が clNone なら何もしない }
    procedure FillRect(const R: TCsRectF; AColor: TGraphicsColor); virtual; abstract;
    { 直線。矢じりは APen の HeadStart・HeadEnd }
    procedure Line(X1, Y1, X2, Y2: Double; const APen: TCsPen); virtual; abstract;
    { 多角形（閉じる）。AFill が clNone なら塗らない }
    procedure Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor); virtual; abstract;
    { 楕円（R に内接） }
    procedure Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor); virtual; abstract;
    { 扇形。角度は度で、3 時の向きが 0、反時計回りが正 }
    procedure Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor); virtual; abstract;
    { 文字 1 行。(X, Y) は、文字の基準線の左端 }
    procedure Text(X, Y: Double; const S: string; const AFont: TCsFontSpec); virtual; abstract;
    { 文字の幅・上の高さ（基準線から上）・下の深さ（基準線から下）（ポイント） }
    function TextWidth(const S: string; const AFont: TCsFontSpec): Double; virtual; abstract;
    function TextAscent(const AFont: TCsFontSpec): Double; virtual;
    function TextDescent(const AFont: TCsFontSpec): Double; virtual;
    { 線の並び（直線・曲線・閉じる）。AFill が clNone なら塗らない。穴のある形のため、閉じた線が複数あるときは、
      塗りは「向きが逆の線は穴」とする（巻き数の規則）。既定の中身は、曲線を細かい直線に分けて、Polygon と Line で描く。
      矢じり（APen の HeadStart・HeadEnd）は、開いた 1 本の線のときだけ付く }
    procedure Path(const ACmds: array of TCsPathCmd; const APen: TCsPen; AFill: TGraphicsColor); virtual;
    { 文字 1 行を、(X, Y) を軸に、AAngle 度（時計回りが正）回して描く。(X, Y) は、回す前の、基準線の左端。
      既定の中身は、AAngle が 0 のときだけ Text。回せない描く先では、回さずに描く }
    procedure TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double); virtual;
    { 画像（png・jpeg・gif・bmp の中身）を R に合わせて描く }
    procedure Image(const R: TCsRectF; const AData: RawByteString; const AExt: string); virtual; abstract;
    { 切り抜き。PushClip から PopClip までは R の中だけに描く（入れ子のときは重なった所） }
    procedure PushClip(const R: TCsRectF); virtual; abstract;
    procedure PopClip; virtual; abstract;
  end;

function CsPointF(X, Y: Double): TCsPointF;
function CsRectF(ALeft, ATop, ARight, ABottom: Double): TCsRectF;
function CsRectFWH(ALeft, ATop, AWidth, AHeight: Double): TCsRectF;
function CsRectFWidth(const R: TCsRectF): Double;
function CsRectFHeight(const R: TCsRectF): Double;
function CsPen(AColor: TGraphicsColor; AWidth: Double = 0.75; ADash: TCsPenDash = pdSolid): TCsPen;
function CsNoPen: TCsPen;
function CsFontSpec(const AName: string; ASize: Double; AColor: TGraphicsColor = 0): TCsFontSpec;
{ 矢じりの三角（線の端 (X2, Y2) に、(X1, Y1) から向かう向き）。大きさは線の太さに合わせる }
procedure CsArrowPoints(X1, Y1, X2, Y2, AWidth: Double; out P1, P2, P3: TCsPointF);
{ 線（X1,Y1）→（X2,Y2）の終点（X2,Y2）に、矢じり・丸・ひし形・四角を描く。P の Polygon と Line だけを使う }
procedure CsDrawHead(P: TCsPainter; X1, Y1, X2, Y2: Double; const APen: TCsPen; AKind: TCsArrowHead);

implementation

const
  ClNone = TGraphicsColor($1FFFFFFF);

procedure TCsPainter.TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double);
begin
  Text(X, Y, S, AFont);
end;

procedure TCsPainter.Path(const ACmds: array of TCsPathCmd; const APen: TCsPen; AFill: TGraphicsColor);
type
  TSub = record
    Pts: array of TCsPointF;
    Closed: Boolean;
  end;
var
  Subs: array of TSub;
  NS, I, J, K, Steps: Integer;
  Sx, Sy, T, U, A0, A1, A2, A3, Len: Double;
  Cx, Cy: Double;
  All: array of TCsPointF;
  NA: Integer;
  PenNone, SegPen: TCsPen;
  Pt0: TCsPointF;

  procedure NewSub(AX, AY: Double);
  begin
    SetLength(Subs, NS + 1);
    Subs[NS].Pts := nil;
    Subs[NS].Closed := False;
    SetLength(Subs[NS].Pts, 1);
    Subs[NS].Pts[0] := CsPointF(AX, AY);
    Inc(NS);
    Sx := AX; Sy := AY;
    Cx := AX; Cy := AY;
  end;

  procedure AddPt(AX, AY: Double);
  var
    L: Integer;
  begin
    if NS = 0 then NewSub(Cx, Cy);
    if Subs[NS - 1].Closed then NewSub(Cx, Cy);          // 閉じたあとの線は、閉じた点から新しく始める
    L := Length(Subs[NS - 1].Pts);
    SetLength(Subs[NS - 1].Pts, L + 1);
    Subs[NS - 1].Pts[L] := CsPointF(AX, AY);
    Cx := AX; Cy := AY;
  end;

  procedure PushAll(const AP: TCsPointF);
  begin
    if NA >= Length(All) then SetLength(All, Max(32, NA * 2));
    All[NA] := AP;
    Inc(NA);
  end;

begin
  Subs := nil;
  NS := 0;
  Cx := 0; Cy := 0; Sx := 0; Sy := 0;
  for I := 0 to High(ACmds) do
    with ACmds[I] do
      case Kind of
        pcMove: NewSub(X1, Y1);
        pcLine: AddPt(X1, Y1);
        pcCubic:
          begin
            // 制御点の折れ線の長さから、分け方を決める
            Len := Hypot(X1 - Cx, Y1 - Cy) + Hypot(X2 - X1, Y2 - Y1) + Hypot(X3 - X2, Y3 - Y2);
            Steps := EnsureRange(Ceil(Len / 2), 6, 48);
            A0 := Cx; A1 := Cy; A2 := 0; A3 := 0;
            for J := 1 to Steps do
            begin
              T := J / Steps;
              U := 1 - T;
              AddPt(U * U * U * A0 + 3 * U * U * T * X1 + 3 * U * T * T * X2 + T * T * T * X3,
                U * U * U * A1 + 3 * U * U * T * Y1 + 3 * U * T * T * Y2 + T * T * T * Y3);
            end;
          end;
        pcClose:
          if NS > 0 then
          begin
            Subs[NS - 1].Closed := True;
            Cx := Sx; Cy := Sy;
          end;
      end;
  if NS = 0 then Exit;
  PenNone := CsNoPen;
  // 閉じた線が 1 本だけ（または、開いた 1 本）なら、塗りと線を一度に描く
  if (NS = 1) and (Length(Subs[0].Pts) >= 2) and (Subs[0].Closed or (AFill = ClNone)) then
  begin
    if Subs[0].Closed then
      Polygon(Subs[0].Pts, APen, AFill)
    else
      for K := 0 to High(Subs[0].Pts) - 1 do
      begin
        { 矢じりは、線の始めの 1 本に始点の分、終わりの 1 本に終点の分だけ付ける }
        SegPen := APen;
        if K > 0 then SegPen.HeadStart := ahNone;
        if K < High(Subs[0].Pts) - 1 then SegPen.HeadEnd := ahNone;
        Line(Subs[0].Pts[K].X, Subs[0].Pts[K].Y, Subs[0].Pts[K + 1].X, Subs[0].Pts[K + 1].Y, SegPen);
      end;
    Exit;
  end;
  // 塗り：全部の線を、1 つの多角形にする。2 本目からは、1 本目の始めの点との間を行って戻る橋をかける（橋は、行きと帰りで消える）
  if AFill <> ClNone then
  begin
    All := nil;
    NA := 0;
    Pt0 := Subs[0].Pts[0];
    for I := 0 to NS - 1 do
    begin
      if Length(Subs[I].Pts) < 2 then Continue;
      if I > 0 then PushAll(Subs[I].Pts[0]);
      for K := 0 to High(Subs[I].Pts) do PushAll(Subs[I].Pts[K]);
      PushAll(Subs[I].Pts[0]);
      if I > 0 then PushAll(Pt0);
    end;
    if NA >= 3 then
    begin
      SetLength(All, NA);
      Polygon(All, PenNone, AFill);
    end;
  end;
  // 線（矢じりは、開いた線が 1 本のときだけ。それ以外は付けない）
  SegPen := APen;
  SegPen.HeadStart := ahNone;
  SegPen.HeadEnd := ahNone;
  if APen.Color <> ClNone then
    for I := 0 to NS - 1 do
    begin
      if Length(Subs[I].Pts) < 2 then Continue;
      if Subs[I].Closed then Polygon(Subs[I].Pts, APen, ClNone)
      else
        for K := 0 to High(Subs[I].Pts) - 1 do
          Line(Subs[I].Pts[K].X, Subs[I].Pts[K].Y, Subs[I].Pts[K + 1].X, Subs[I].Pts[K + 1].Y, SegPen);
    end;
end;

function TCsPainter.TextAscent(const AFont: TCsFontSpec): Double;
begin
  Result := AFont.Size * 0.8;
end;

function TCsPainter.TextDescent(const AFont: TCsFontSpec): Double;
begin
  Result := AFont.Size * 0.2;
end;

function CsPointF(X, Y: Double): TCsPointF;
begin
  Result.X := X;
  Result.Y := Y;
end;

function CsRectF(ALeft, ATop, ARight, ABottom: Double): TCsRectF;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Right := ARight;
  Result.Bottom := ABottom;
end;

function CsRectFWH(ALeft, ATop, AWidth, AHeight: Double): TCsRectF;
begin
  Result := CsRectF(ALeft, ATop, ALeft + AWidth, ATop + AHeight);
end;

function CsRectFWidth(const R: TCsRectF): Double;
begin
  Result := R.Right - R.Left;
end;

function CsRectFHeight(const R: TCsRectF): Double;
begin
  Result := R.Bottom - R.Top;
end;

function CsPen(AColor: TGraphicsColor; AWidth: Double; ADash: TCsPenDash): TCsPen;
begin
  Result := Default(TCsPen);
  Result.Color := AColor;
  Result.Width := AWidth;
  Result.Dash := ADash;
end;

function CsNoPen: TCsPen;
begin
  Result := CsPen(ClNone, 0);
end;

function CsFontSpec(const AName: string; ASize: Double; AColor: TGraphicsColor): TCsFontSpec;
begin
  Result := Default(TCsFontSpec);
  Result.Name := AName;
  Result.Size := ASize;
  Result.Color := AColor;
end;

procedure CsArrowPoints(X1, Y1, X2, Y2, AWidth: Double; out P1, P2, P3: TCsPointF);
var
  L, UX, UY, Len, Half: Double;
begin
  L := Hypot(X2 - X1, Y2 - Y1);
  if L < 1E-9 then begin UX := 1; UY := 0; end
  else begin UX := (X2 - X1) / L; UY := (Y2 - Y1) / L; end;
  Len := Max(6, AWidth * 4);              // 矢じりの長さ
  Half := Len * 0.45;                     // 矢じりの幅の半分
  P1 := CsPointF(X2, Y2);
  P2 := CsPointF(X2 - UX * Len - UY * Half, Y2 - UY * Len + UX * Half);
  P3 := CsPointF(X2 - UX * Len + UY * Half, Y2 - UY * Len - UX * Half);
end;

procedure CsDrawHead(P: TCsPainter; X1, Y1, X2, Y2: Double; const APen: TCsPen; AKind: TCsArrowHead);
const
  White = TGraphicsColor($FFFFFF);
var
  L, UX, UY, Len, Half: Double;
  Hd: TCsPen;

  function Pt(AAlong, ASide: Double): TCsPointF;      // 終点から、線の向きに AAlong、横に ASide
  begin
    Result := CsPointF(X2 + UX * AAlong - UY * ASide, Y2 + UY * AAlong + UX * ASide);
  end;

  procedure Tri(AShift: Double);
  begin
    P.Polygon([Pt(AShift, 0), Pt(AShift - Len, Half), Pt(AShift - Len, -Half)], CsNoPen, APen.Color);
  end;

  procedure Chevron(AShift: Double);
  begin
    P.Line(Pt(AShift - Len, Half).X, Pt(AShift - Len, Half).Y, Pt(AShift, 0).X, Pt(AShift, 0).Y, Hd);
    P.Line(Pt(AShift - Len, -Half).X, Pt(AShift - Len, -Half).Y, Pt(AShift, 0).X, Pt(AShift, 0).Y, Hd);
  end;

  procedure Mark(const APts: array of TCsPointF; AOpen: Boolean);
  begin
    if AOpen then P.Polygon(APts, Hd, White) else P.Polygon(APts, Hd, APen.Color);
  end;

var
  I: Integer;
  R: Double;
  Pts: array of TCsPointF;
  Ang: Double;
begin
  if (AKind = ahNone) or (APen.Color = TGraphicsColor($1FFFFFFF)) then Exit;
  L := Hypot(X2 - X1, Y2 - Y1);
  if L < 1E-9 then begin UX := 1; UY := 0; end
  else begin UX := (X2 - X1) / L; UY := (Y2 - Y1) / L; end;
  Len := Max(6, APen.Width * 4);
  Half := Len * 0.45;
  Hd := APen;
  Hd.HeadStart := ahNone;
  Hd.HeadEnd := ahNone;
  Hd.Dash := pdSolid;
  if Hd.Width > 2 then Hd.Width := 2;
  case AKind of
    ahTriangle: Tri(0);
    ahDoubleTriangle: begin Tri(0); Tri(-Len * 0.9); end;
    ahOpen: Chevron(0);
    ahDoubleOpen: begin Chevron(0); Chevron(-Len * 0.7); end;
    ahCircle, ahCircleOpen:
      begin
        R := Len * 0.4;
        Pts := nil;
        SetLength(Pts, 20);
        for I := 0 to 19 do
        begin
          Ang := 2 * Pi * I / 20;
          Pts[I] := Pt(-R + R * Cos(Ang), R * Sin(Ang));
        end;
        Mark(Pts, AKind = ahCircleOpen);
      end;
    ahDiamond, ahDiamondOpen:
      Mark([Pt(0, 0), Pt(-Len * 0.5, Half * 0.9), Pt(-Len, 0), Pt(-Len * 0.5, -Half * 0.9)], AKind = ahDiamondOpen);
    ahSquare, ahSquareOpen:
      begin
        R := Len * 0.4;
        Mark([Pt(0, R), Pt(-2 * R, R), Pt(-2 * R, -R), Pt(0, -R)], AKind = ahSquareOpen);
      end;
  end;
end;

end.
