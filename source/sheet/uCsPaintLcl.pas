{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsPaintLcl
  画面に描く先（設計書 TCsheet_Extension_Design.md 3.1）。TCsPainter（uCsPaint）の座標（ポイント）を画素に直して、TCanvas に描く。
  シートの上の浮かぶ物と、印刷プレビューのページの絵に使う。
  画素の位置 = Origin + ポイント × Scale（Scale は 1 ポイントあたりの画素。拡大 100 %・96 dpi なら 96 / 72）。 }
unit uCsPaintLcl;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  {$IFDEF MSWINDOWS}Windows,{$ENDIF}
  Classes, SysUtils, Types, Math, Graphics, LCLType, LCLIntf, GraphType, uCsPaint;

type
  TCsLclPainter = class(TCsPainter)
  private
    FCanvas: TCanvas;
    FClipDepth: Integer;
    FSaved: array of Integer;          // PushClip ごとの SaveDC の番号
    function PX(V: Double): Integer;
    function PY(V: Double): Integer;
    function PtR(const R: TCsRectF): TRect;
    procedure SetupPen(const APen: TCsPen);
    procedure SetupFont(const AFont: TCsFontSpec);
    procedure DrawHead(X1, Y1, X2, Y2: Double; const APen: TCsPen; AHead: TCsArrowHead);
  public
    OriginX, OriginY: Integer;         // ポイントの (0, 0) が来る画素
    Scale: Double;                     // 1 ポイントあたりの画素
    DefaultFontName: string;           // フォントの名前が '' のとき
    constructor Create(ACanvas: TCanvas; AOriginX, AOriginY: Integer; AScale: Double);
    destructor Destroy; override;
    procedure FillRect(const R: TCsRectF; AColor: TGraphicsColor); override;
    procedure Line(X1, Y1, X2, Y2: Double; const APen: TCsPen); override;
    procedure Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor); override;
    procedure Text(X, Y: Double; const S: string; const AFont: TCsFontSpec); override;
    procedure TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double); override;
    function TextWidth(const S: string; const AFont: TCsFontSpec): Double; override;
    function TextAscent(const AFont: TCsFontSpec): Double; override;
    function TextDescent(const AFont: TCsFontSpec): Double; override;
    procedure Image(const R: TCsRectF; const AData: RawByteString; const AExt: string); override;
    procedure PushClip(const R: TCsRectF); override;
    procedure PopClip; override;
    property Canvas: TCanvas read FCanvas;
  end;

implementation

const
  ClNoneV = TGraphicsColor($1FFFFFFF);

constructor TCsLclPainter.Create(ACanvas: TCanvas; AOriginX, AOriginY: Integer; AScale: Double);
begin
  inherited Create;
  FCanvas := ACanvas;
  OriginX := AOriginX;
  OriginY := AOriginY;
  if AScale <= 0 then AScale := 96 / 72;
  Scale := AScale;
end;

destructor TCsLclPainter.Destroy;
begin
  while FClipDepth > 0 do PopClip;     // 閉じ忘れた切り抜きを戻す
  inherited Destroy;
end;

function TCsLclPainter.PX(V: Double): Integer;
begin
  Result := OriginX + Round(V * Scale);
end;

function TCsLclPainter.PY(V: Double): Integer;
begin
  Result := OriginY + Round(V * Scale);
end;

function TCsLclPainter.PtR(const R: TCsRectF): TRect;
begin
  Result := Rect(PX(R.Left), PY(R.Top), PX(R.Right), PY(R.Bottom));
end;

procedure TCsLclPainter.SetupPen(const APen: TCsPen);
begin
  if APen.Color = ClNoneV then
  begin
    FCanvas.Pen.Style := psClear;
    Exit;
  end;
  FCanvas.Pen.Color := TColor(APen.Color);
  FCanvas.Pen.Width := Max(1, Round(APen.Width * Scale));
  case APen.Dash of
    pdDash: FCanvas.Pen.Style := psDash;
    pdDot: FCanvas.Pen.Style := psDot;
    pdDashDot: FCanvas.Pen.Style := psDashDot;
  else
    FCanvas.Pen.Style := psSolid;
  end;
end;

procedure TCsLclPainter.SetupFont(const AFont: TCsFontSpec);
var
  St: TFontStyles;
begin
  if AFont.Name <> '' then FCanvas.Font.Name := AFont.Name
  else if DefaultFontName <> '' then FCanvas.Font.Name := DefaultFontName;
  FCanvas.Font.Height := -Max(1, Round(AFont.Size * Scale));
  St := [];
  if AFont.Bold then Include(St, fsBold);
  if AFont.Italic then Include(St, fsItalic);
  if AFont.Underline then Include(St, fsUnderline);
  if AFont.StrikeOut then Include(St, fsStrikeOut);
  FCanvas.Font.Style := St;
  if AFont.Color = ClNoneV then FCanvas.Font.Color := clBlack else FCanvas.Font.Color := TColor(AFont.Color);
end;

procedure TCsLclPainter.FillRect(const R: TCsRectF; AColor: TGraphicsColor);
begin
  if AColor = ClNoneV then Exit;
  FCanvas.Brush.Style := bsSolid;
  FCanvas.Brush.Color := TColor(AColor);
  FCanvas.FillRect(PtR(R));
end;

procedure TCsLclPainter.DrawHead(X1, Y1, X2, Y2: Double; const APen: TCsPen; AHead: TCsArrowHead);
begin
  CsDrawHead(Self, X1, Y1, X2, Y2, APen, AHead);
end;

procedure TCsLclPainter.Line(X1, Y1, X2, Y2: Double; const APen: TCsPen);
begin
  if APen.Color = ClNoneV then Exit;
  SetupPen(APen);
  FCanvas.Line(PX(X1), PY(Y1), PX(X2), PY(Y2));
  SetupPen(APen);
  DrawHead(X2, Y2, X1, Y1, APen, APen.HeadStart);
  SetupPen(APen);
  DrawHead(X1, Y1, X2, Y2, APen, APen.HeadEnd);
end;

procedure TCsLclPainter.Polygon(const P: array of TCsPointF; const APen: TCsPen; AFill: TGraphicsColor);
var
  Pts: array of TPoint;
  I: Integer;
begin
  if Length(P) < 2 then Exit;
  Pts := nil;
  SetLength(Pts, Length(P));
  for I := 0 to High(P) do Pts[I] := Point(PX(P[I].X), PY(P[I].Y));
  SetupPen(APen);
  if AFill = ClNoneV then FCanvas.Brush.Style := bsClear
  else
  begin
    FCanvas.Brush.Style := bsSolid;
    FCanvas.Brush.Color := TColor(AFill);
  end;
  FCanvas.Polygon(Pts);
  FCanvas.Brush.Style := bsSolid;
end;

procedure TCsLclPainter.Ellipse(const R: TCsRectF; const APen: TCsPen; AFill: TGraphicsColor);
begin
  SetupPen(APen);
  if AFill = ClNoneV then FCanvas.Brush.Style := bsClear
  else
  begin
    FCanvas.Brush.Style := bsSolid;
    FCanvas.Brush.Color := TColor(AFill);
  end;
  FCanvas.Ellipse(PtR(R));
  FCanvas.Brush.Style := bsSolid;
end;

procedure TCsLclPainter.Pie(const R: TCsRectF; AStart, ASweep: Double; const APen: TCsPen; AFill: TGraphicsColor);
var
  Rc: TRect;
begin
  SetupPen(APen);
  if AFill = ClNoneV then FCanvas.Brush.Style := bsClear
  else
  begin
    FCanvas.Brush.Style := bsSolid;
    FCanvas.Brush.Color := TColor(AFill);
  end;
  Rc := PtR(R);
  { LCL の RadialPie は、角度を 1/16 度で渡す（3 時が 0、反時計回り） }
  FCanvas.RadialPie(Rc.Left, Rc.Top, Rc.Right, Rc.Bottom, Round(AStart * 16), Round(ASweep * 16));
  FCanvas.Brush.Style := bsSolid;
end;

procedure TCsLclPainter.Text(X, Y: Double; const S: string; const AFont: TCsFontSpec);
var
  TM: TLCLTextMetric;
begin
  SetupFont(AFont);
  FCanvas.Brush.Style := bsClear;
  if FCanvas.GetTextMetrics(TM) then
    FCanvas.TextOut(PX(X), PY(Y) - TM.Ascender, S)
  else
    FCanvas.TextOut(PX(X), PY(Y) - Round(AFont.Size * Scale * 0.8), S);
  FCanvas.Brush.Style := bsSolid;
end;

{ 文字を (X, Y)（基準線の左端）を軸に、AAngle 度（時計回りが正）回して描く。フォントの Orientation（1/10 度、反時計回りが正）を使う。
  TextOut は、回す前の左上を指すので、基準線の左端から上へ Ascender だけ戻った点を、回して渡す }
procedure TCsLclPainter.TextRot(X, Y: Double; const S: string; const AFont: TCsFontSpec; AAngle: Double);
var
  TM: TLCLTextMetric;
  Asc, A: Double;
begin
  if Abs(AAngle) < 0.05 then
  begin
    Text(X, Y, S, AFont);
    Exit;
  end;
  SetupFont(AFont);
  if FCanvas.GetTextMetrics(TM) then Asc := TM.Ascender / Scale else Asc := AFont.Size * 0.8;
  A := DegToRad(AAngle);
  FCanvas.Font.Orientation := Round(-AAngle * 10);
  FCanvas.Brush.Style := bsClear;
  FCanvas.TextOut(PX(X + Asc * Sin(A)), PY(Y - Asc * Cos(A)), S);
  FCanvas.Brush.Style := bsSolid;
  FCanvas.Font.Orientation := 0;
end;

function TCsLclPainter.TextWidth(const S: string; const AFont: TCsFontSpec): Double;
begin
  SetupFont(AFont);
  Result := FCanvas.TextWidth(S) / Scale;
end;

function TCsLclPainter.TextAscent(const AFont: TCsFontSpec): Double;
var
  TM: TLCLTextMetric;
begin
  SetupFont(AFont);
  if FCanvas.GetTextMetrics(TM) then Result := TM.Ascender / Scale else Result := inherited TextAscent(AFont);
end;

function TCsLclPainter.TextDescent(const AFont: TCsFontSpec): Double;
var
  TM: TLCLTextMetric;
begin
  SetupFont(AFont);
  if FCanvas.GetTextMetrics(TM) then Result := TM.Descender / Scale else Result := inherited TextDescent(AFont);
end;

procedure TCsLclPainter.Image(const R: TCsRectF; const AData: RawByteString; const AExt: string);
var
  P: TPicture;
  M: TMemoryStream;
begin
  if AData = '' then Exit;
  P := TPicture.Create;
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(AData[1], Length(AData));
    M.Position := 0;
    try
      P.LoadFromStreamWithFileExt(M, '.' + AExt);
      if (P.Graphic <> nil) and not P.Graphic.Empty then FCanvas.StretchDraw(PtR(R), P.Graphic);
    except
      { 読めない絵は描かない }
    end;
  finally
    M.Free;
    P.Free;
  end;
end;

procedure TCsLclPainter.PushClip(const R: TCsRectF);
var
  Rc: TRect;
begin
  Rc := PtR(R);
  SetLength(FSaved, FClipDepth + 1);
  FSaved[FClipDepth] := SaveDC(FCanvas.Handle);
  Inc(FClipDepth);
  IntersectClipRect(FCanvas.Handle, Rc.Left, Rc.Top, Rc.Right, Rc.Bottom);
end;

procedure TCsLclPainter.PopClip;
begin
  if FClipDepth <= 0 then Exit;
  Dec(FClipDepth);
  RestoreDC(FCanvas.Handle, FSaved[FClipDepth]);
end;

end.
