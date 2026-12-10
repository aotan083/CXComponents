{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsShapeGeom
  プリセット図形の解釈部（設計書 TCsheet_Extension_Design.md 10.2）。
  形の定義（uCsShapeGeomData.inc。ECMA-376 の電子の付録を、tools/gen_shape_geom.py で表に変えたもの）を読み、
  図形の幅と高さ・調整値から、次を計算して返す。
    ・描く線の並び（直線・3 次のベジェ曲線・閉じる。円弧は、ここで曲線に直す）と、線ごとの塗り方・線を引くか
    ・接続点（位置と向き）
    ・文字の枠
    ・変形のつまみ（位置と、動かせる範囲・対応する調整値）
  座標は、図形の左上を (0, 0) とする、幅 W・高さ H のポイント。回転・反転は、使う側が点を変えて行う。
  LCL を使わない。 }
unit uCsShapeGeom;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, GraphType, uCsPaint;

type
  { 線の入れ物（path）の塗り方。gfNone は塗らない。ほかは、図形の塗りの色を暗く・明るくして塗る }
  TCsGeomFill = (gfNorm, gfNone, gfDarken, gfDarkenLess, gfLighten, gfLightenLess);

  TCsGeomPath = record
    Fill: TCsGeomFill;
    Stroke: Boolean;
    Cmds: TCsPathCmds;                   // 絶対の座標（W・H に合わせてある）。円弧は 3 次の曲線になっている
  end;

  TCsGeomCxn = record
    X, Y: Double;
    Ang: Double;                         // 線が出ていく向き（度。3 時が 0、時計回りが正）
  end;

  { 変形のつまみ。Polar が False なら、(X, Y) を動かして AdjX・AdjY を変える。True なら、角度（AdjX）と半径（AdjY） }
  TCsGeomHandle = record
    Polar: Boolean;
    X, Y: Double;
    AdjX, AdjY: Integer;                 // 変える調整値の番号（-1 は、変えない）
    MinX, MaxX, MinY, MaxY: Double;      // 調整値の動かせる範囲（調整値の単位）
  end;

  TCsGeomResult = record
    Paths: array of TCsGeomPath;
    Cxns: array of TCsGeomCxn;
    Handles: array of TCsGeomHandle;
    TextRect: TCsRectF;                  // 文字の枠（HasTextRect が False なら、図形の全体）
    HasTextRect: Boolean;
  end;

{ 形の数と、番号から名前。見つからない名前は -1 }
function CsGeomCount: Integer;
function CsGeomName(AIndex: Integer): string;
function CsGeomFind(const AName: string): Integer;
{ 調整値の数と、番号 I の名前・既定の値（定義の avLst の並びの順） }
function CsGeomAdjCount(AIndex: Integer): Integer;
function CsGeomAdjName(AIndex, I: Integer): string;
function CsGeomAdjDefault(AIndex, I: Integer): Double;
{ 塗れる形か（1 つでも、塗る線の入れ物がある）。コネクターのような、線だけの形は False }
function CsGeomFillable(AIndex: Integer): Boolean;
{ 塗らずに線だけを引く、開いた線（閉じていない線の入れ物）を持つか。始点・終点の矢じりを付けられる形（コネクター・円弧など） }
function CsGeomHasOpenLine(AIndex: Integer): Boolean;
{ 計算する。AAdj は、先頭から調整値を置き換える（短ければ、残りは既定の値）。W・H は 0 より大きいこと }
procedure CsGeomEval(AIndex: Integer; W, H: Double; const AAdj: array of Double; out ARes: TCsGeomResult);
{ 塗りの色を、図形の塗り方に合わせて暗く・明るくする（色は BGR の整数。gfNorm・gfNone はそのまま） }
function CsGeomShade(AColor: TGraphicsColor; AFill: TCsGeomFill): TGraphicsColor;

implementation

{$I uCsShapeGeomData.inc}

type
  TGeomOp = (goMulDiv, goAddSub, goAddDiv, goCond, goAbs, goAt2, goCat2, goCos, goMax, goMin, goMod, goPin, goSat2,
    goSin, goSqrt, goTan, goVal);

  TGeomGuide = record
    Op: TGeomOp;
    Dest, A, B, C: Integer;              // 値の表の番号
  end;

  TGeomCmd = record
    Kind: Char;                          // M L A Q U Z
    Arg: array[0..5] of Integer;         // 値の表の番号
  end;

  TGeomPathDef = record
    Fill: TCsGeomFill;
    Stroke: Boolean;
    PW, PH: Integer;                     // 値の表の番号（-1 は、図形の大きさ）
    Cmds: array of TGeomCmd;
  end;

  TGeomHandleDef = record
    Polar: Boolean;
    GdRef: array[0..1] of Integer;       // 調整値の番号
    MinV, MaxV: array[0..1] of Integer;  // 値の表の番号（-1 は、なし）
    PX, PY: Integer;
  end;

  TGeomDef = class
  public
    Values: array of Double;             // 値の表：組み込み → 調整値 → 計算式 → 定数
    AdjNames: array of string;
    AdjBase: Integer;
    Guides: array of TGeomGuide;
    Cxns: array of record Ang, X, Y: Integer; end;
    Handles: array of TGeomHandleDef;
    HasRect: Boolean;
    RectL, RectT, RectR, RectB: Integer;
    Paths: array of TGeomPathDef;
  end;

const
  { 組み込みの名前。値の表の先頭の並び。ここを変えたら、EvalBuiltins も合わせる }
  NBuiltin = 10 + 10 * 3 + 8;
  BuiltinHead: array[0..9] of string = ('l', 't', 'r', 'b', 'w', 'h', 'hc', 'vc', 'ss', 'ls');
  Divs: array[0..9] of Integer = (2, 3, 4, 5, 6, 8, 10, 12, 16, 32);
  AngNames: array[0..7] of string = ('cd2', 'cd3', 'cd4', 'cd8', '3cd4', '3cd8', '5cd8', '7cd8');
  AngVals: array[0..7] of Double = (10800000, 7200000, 5400000, 2700000, 16200000, 8100000, 13500000, 18900000);

var
  Defs: array of TGeomDef;

function BuiltinName(I: Integer): string;
begin
  if I < 10 then Exit(BuiltinHead[I]);
  Dec(I, 10);
  case I div 10 of
    0: Result := 'wd' + IntToStr(Divs[I mod 10]);
    1: Result := 'hd' + IntToStr(Divs[I mod 10]);
  else
    Result := 'ssd' + IntToStr(Divs[I mod 10]);
  end;
  if I >= 30 then Result := AngNames[I - 30];
end;

function CsGeomCount: Integer;
begin
  Result := GeomShapeCount;
end;

function CsGeomName(AIndex: Integer): string;
begin
  Result := GeomShapeNames[AIndex];
end;

function CsGeomFind(const AName: string): Integer;
var
  I: Integer;
begin
  for I := 0 to GeomShapeCount - 1 do
    if GeomShapeNames[I] = AName then Exit(I);
  Result := -1;
end;

function Split(const S: string; ADelim: Char): TStringArray;
var
  I, Start, N: Integer;
begin
  Result := nil;
  N := 0;
  Start := 1;
  for I := 1 to Length(S) + 1 do
    if (I > Length(S)) or (S[I] = ADelim) then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(S, Start, I - Start);
      Inc(N);
      Start := I + 1;
    end;
end;

{ 定義の文字を読んで、計算の用意（TGeomDef）にする }
function Compile(AIndex: Integer): TGeomDef;
var
  Names: TStringList;
  Consts: array of Double;
  Lines, Tok: TStringArray;
  L, I, K, Cur: Integer;
  Text: string;
  TmpGuides: array of TGeomGuide;

  { 名前か数を、値の表の番号にする。計算式の名前は、後から決まるので、番号を先に取る }
  function Ref(const ATok: string): Integer;
  var
    V: Double;
    P: Integer;
    FS: TFormatSettings;
  begin
    FS := DefaultFormatSettings;
    FS.DecimalSeparator := '.';
    P := Names.IndexOf(ATok);
    if P >= 0 then Exit(P);
    if TryStrToFloat(ATok, V, FS) then
    begin
      // 数は、名前の表に '#' を付けて入れて、重ならないようにする
      P := Names.IndexOf('#' + ATok);
      if P < 0 then
      begin
        P := Names.Add('#' + ATok);
        SetLength(Consts, Length(Consts) + 1);
        Consts[High(Consts)] := V;
        Names.Objects[P] := TObject(PtrInt(High(Consts)));
      end;
      Exit(P);
    end;
    Result := -1;
  end;

  function RefOpt(const ATok: string): Integer;
  begin
    if ATok = '-' then Result := -1 else Result := Ref(ATok);
  end;

  function OpOf(const S: string): TGeomOp;
  begin
    case S of
      '*/': Result := goMulDiv;
      '+-': Result := goAddSub;
      '+/': Result := goAddDiv;
      '?:': Result := goCond;
      'abs': Result := goAbs;
      'at2': Result := goAt2;
      'cat2': Result := goCat2;
      'cos': Result := goCos;
      'max': Result := goMax;
      'min': Result := goMin;
      'mod': Result := goMod;
      'pin': Result := goPin;
      'sat2': Result := goSat2;
      'sin': Result := goSin;
      'sqrt': Result := goSqrt;
      'tan': Result := goTan;
    else
      Result := goVal;
    end;
  end;

begin
  Result := TGeomDef.Create;
  Names := TStringList.Create;
  try
    Consts := nil;
    TmpGuides := nil;
    for I := 0 to NBuiltin - 1 do Names.Add(BuiltinName(I));
    Text := GeomShapeDefs[AIndex];
    Lines := Split(Text, '|');
    // 1 回目：調整値と計算式の名前に、先に番号を振る（式が、後ろの式の名前を使うことがあるため）
    Result.AdjBase := Names.Count;
    for L := 0 to High(Lines) do
    begin
      Tok := Split(Lines[L], ' ');
      if (Length(Tok) = 3) and (Tok[0] = 'V') then
      begin
        SetLength(Result.AdjNames, Length(Result.AdjNames) + 1);
        Result.AdjNames[High(Result.AdjNames)] := Tok[1];
        Names.AddObject(Tok[1], TObject(PtrInt(-1)));
      end;
    end;
    for L := 0 to High(Lines) do
    begin
      Tok := Split(Lines[L], ' ');
      if (Tok[0] = 'G') and (Names.IndexOf(Tok[1]) < 0) then Names.AddObject(Tok[1], TObject(PtrInt(-1)));
    end;
    // 定数は、名前の表の後ろに足していく（番号は、名前の表の番号。値は、あとで値の表に写す）
    // 2 回目：中身
    for L := 0 to High(Lines) do
    begin
      Tok := Split(Lines[L], ' ');
      case Tok[0][1] of
        'V': ;
        'G':
          begin
            SetLength(TmpGuides, Length(TmpGuides) + 1);
            with TmpGuides[High(TmpGuides)] do
            begin
              Op := OpOf(Tok[2]);
              Dest := Names.IndexOf(Tok[1]);
              A := Ref(Tok[3]);
              if Length(Tok) > 4 then B := Ref(Tok[4]) else B := 0;
              if Length(Tok) > 5 then C := Ref(Tok[5]) else C := 0;
            end;
          end;
        'C':
          begin
            SetLength(Result.Cxns, Length(Result.Cxns) + 1);
            with Result.Cxns[High(Result.Cxns)] do begin Ang := Ref(Tok[1]); X := Ref(Tok[2]); Y := Ref(Tok[3]); end;
          end;
        'X', 'Y':
          begin
            SetLength(Result.Handles, Length(Result.Handles) + 1);
            with Result.Handles[High(Result.Handles)] do
            begin
              Polar := Tok[0] = 'Y';
              // Tok[1..6]：gdRefA minA maxA gdRefB minB maxB
              GdRef[0] := -1; GdRef[1] := -1;
              if Tok[1] <> '-' then GdRef[0] := Names.IndexOf(Tok[1]) - Result.AdjBase;
              if Tok[4] <> '-' then GdRef[1] := Names.IndexOf(Tok[4]) - Result.AdjBase;
              if (GdRef[0] < 0) or (GdRef[0] >= Length(Result.AdjNames)) then GdRef[0] := -1;
              if (GdRef[1] < 0) or (GdRef[1] >= Length(Result.AdjNames)) then GdRef[1] := -1;
              MinV[0] := RefOpt(Tok[2]); MaxV[0] := RefOpt(Tok[3]);
              MinV[1] := RefOpt(Tok[5]); MaxV[1] := RefOpt(Tok[6]);
              PX := Ref(Tok[7]);
              PY := Ref(Tok[8]);
            end;
          end;
        'T':
          begin
            Result.HasRect := True;
            Result.RectL := Ref(Tok[1]); Result.RectT := Ref(Tok[2]);
            Result.RectR := Ref(Tok[3]); Result.RectB := Ref(Tok[4]);
          end;
        'P':
          begin
            SetLength(Result.Paths, Length(Result.Paths) + 1);
            with Result.Paths[High(Result.Paths)] do
            begin
              PW := RefOpt(Tok[1]); PH := RefOpt(Tok[2]);
              case Tok[3] of
                'z': Fill := gfNone;
                'd': Fill := gfDarkenLess;
                'D': Fill := gfDarken;
                'l': Fill := gfLightenLess;
                'L': Fill := gfLighten;
              else
                Fill := gfNorm;
              end;
              Stroke := Tok[4] = '1';
              Cmds := nil;
            end;
          end;
        'M', 'L', 'A', 'Q', 'U', 'Z':
          begin
            K := Length(Result.Paths[High(Result.Paths)].Cmds);
            SetLength(Result.Paths[High(Result.Paths)].Cmds, K + 1);
            with Result.Paths[High(Result.Paths)].Cmds[K] do
            begin
              Kind := Tok[0][1];
              for I := 1 to High(Tok) do Arg[I - 1] := Ref(Tok[I]);
            end;
          end;
      end;
    end;
    // 値の表を作る：組み込み・調整値・計算式の値の場所と、定数
    Result.Guides := TmpGuides;
    SetLength(Result.Values, Names.Count);
    for I := 0 to Names.Count - 1 do
    begin
      Cur := PtrInt(Names.Objects[I]);
      if (Length(Names[I]) > 0) and (Names[I][1] = '#') then Result.Values[I] := Consts[Cur]
      else Result.Values[I] := 0;
    end;
    // 調整値の既定の値
    for L := 0 to High(Lines) do
    begin
      Tok := Split(Lines[L], ' ');
      if (Tok[0] = 'V') and (Length(Tok) = 3) then
        Result.Values[Names.IndexOf(Tok[1])] := StrToFloat(Tok[2], DefaultFormatSettings);
    end;
  finally
    Names.Free;
  end;
end;

function GetDef(AIndex: Integer): TGeomDef;
begin
  if Length(Defs) = 0 then SetLength(Defs, GeomShapeCount);
  if Defs[AIndex] = nil then Defs[AIndex] := Compile(AIndex);
  Result := Defs[AIndex];
end;

function CsGeomAdjCount(AIndex: Integer): Integer;
begin
  Result := Length(GetDef(AIndex).AdjNames);
end;

function CsGeomAdjName(AIndex, I: Integer): string;
begin
  Result := GetDef(AIndex).AdjNames[I];
end;

function CsGeomAdjDefault(AIndex, I: Integer): Double;
var
  D: TGeomDef;
begin
  D := GetDef(AIndex);
  Result := D.Values[D.AdjBase + I];
end;

function Ang(V: Double): Double;
begin
  Result := V / 60000 * Pi / 180;
end;

procedure EvalBuiltins(var V: array of Double; W, H: Double);
var
  I, J: Integer;
  Ss: Double;
begin
  Ss := Min(W, H);
  V[0] := 0; V[1] := 0; V[2] := W; V[3] := H; V[4] := W; V[5] := H;
  V[6] := W / 2; V[7] := H / 2; V[8] := Ss; V[9] := Max(W, H);
  for I := 0 to 9 do
  begin
    J := 10 + I;
    V[J] := W / Divs[I];
    V[J + 10] := H / Divs[I];
    V[J + 20] := Ss / Divs[I];
  end;
  for I := 0 to 7 do V[40 + I] := AngVals[I];
end;

function EvalGuide(const G: TGeomGuide; const V: array of Double): Double;
var
  A, B, C: Double;
begin
  A := V[G.A]; B := V[G.B]; C := V[G.C];
  case G.Op of
    goMulDiv: if C = 0 then Result := 0 else Result := A * B / C;
    goAddSub: Result := A + B - C;
    goAddDiv: if C = 0 then Result := 0 else Result := (A + B) / C;
    goCond: if A > 0 then Result := B else Result := C;
    goAbs: Result := Abs(A);
    goAt2: Result := ArcTan2(B, A) * 180 / Pi * 60000;
    goCat2: Result := A * Cos(ArcTan2(C, B));
    goCos: Result := A * Cos(Ang(B));
    goMax: Result := Max(A, B);
    goMin: Result := Min(A, B);
    goMod: Result := Sqrt(A * A + B * B + C * C);
    goPin: if B < A then Result := A else if B > C then Result := C else Result := B;
    goSat2: Result := A * Sin(ArcTan2(C, B));
    goSin: Result := A * Sin(Ang(B));
    goSqrt: if A < 0 then Result := 0 else Result := Sqrt(A);
    goTan: Result := A * Tan(Ang(B));
  else
    Result := A;
  end;
end;

{ ---------- 円弧 → 3 次の曲線 ---------- }

procedure AddCmd(var ACmds: TCsPathCmds; var N: Integer; AKind: TCsPathCmdKind; X1, Y1, X2, Y2, X3, Y3: Double);
begin
  if N >= Length(ACmds) then SetLength(ACmds, Max(16, N * 2));
  ACmds[N].Kind := AKind;
  ACmds[N].X1 := X1; ACmds[N].Y1 := Y1; ACmds[N].X2 := X2; ACmds[N].Y2 := Y2; ACmds[N].X3 := X3; ACmds[N].Y3 := Y3;
  Inc(N);
end;

{ 今の点 (CX0, CY0) から、半径 (WR, HR)・始めの角度 AStV・振る角度 ASwV（どちらも見た目の角度。ラジアン）の円弧を、曲線で足す。
  終わりの点を AEndX・AEndY に返す }
procedure AddArc(var ACmds: TCsPathCmds; var N: Integer; CX0, CY0, WR, HR, AStV, ASwV: Double; out AEndX, AEndY: Double);
var
  T0, T1, Cx, Cy, Seg, Dt, K, X0, Y0, X3, Y3, Ta, Tb: Double;
  I, NS: Integer;
begin
  AEndX := CX0;
  AEndY := CY0;
  if (WR <= 0) or (HR <= 0) or (ASwV = 0) then Exit;
  // 見た目の角度 → 楕円の上の角度（媒介変数）。1 周を越えないように、見た目の角度の近くに合わせる
  T0 := ArcTan2(WR * Sin(AStV), HR * Cos(AStV));
  T0 := T0 + 2 * Pi * Round((AStV - T0) / (2 * Pi));
  T1 := ArcTan2(WR * Sin(AStV + ASwV), HR * Cos(AStV + ASwV));
  T1 := T1 + 2 * Pi * Round((AStV + ASwV - T1) / (2 * Pi));
  Cx := CX0 - WR * Cos(T0);
  Cy := CY0 - HR * Sin(T0);
  Seg := T1 - T0;
  NS := Max(1, Ceil(Abs(Seg) / (Pi / 2) - 1E-9));
  Dt := Seg / NS;
  K := 4 / 3 * Tan(Dt / 4);
  for I := 0 to NS - 1 do
  begin
    Ta := T0 + I * Dt;
    Tb := Ta + Dt;
    X0 := Cx + WR * Cos(Ta); Y0 := Cy + HR * Sin(Ta);
    X3 := Cx + WR * Cos(Tb); Y3 := Cy + HR * Sin(Tb);
    AddCmd(ACmds, N, pcCubic,
      X0 - K * WR * Sin(Ta), Y0 + K * HR * Cos(Ta),
      X3 + K * WR * Sin(Tb), Y3 - K * HR * Cos(Tb),
      X3, Y3);
  end;
  AEndX := Cx + WR * Cos(T1);
  AEndY := Cy + HR * Sin(T1);
end;

procedure CsGeomEval(AIndex: Integer; W, H: Double; const AAdj: array of Double; out ARes: TCsGeomResult);
var
  D: TGeomDef;
  V: array of Double;
  I, J, N: Integer;
  Sx, Sy, Pw, Ph, Cx, Cy, Ex, Ey: Double;
  Cm: TCsPathCmds;
  HD: TGeomHandleDef;

  function Val(AIdx: Integer): Double;
  begin
    Result := V[AIdx];
  end;

  function ValOr(AIdx: Integer; ADef: Double): Double;
  begin
    if AIdx < 0 then Result := ADef else Result := V[AIdx];
  end;

begin
  ARes := Default(TCsGeomResult);
  D := GetDef(AIndex);
  SetLength(V, Length(D.Values));
  Move(D.Values[0], V[0], Length(V) * SizeOf(Double));
  EvalBuiltins(V, W, H);
  for I := 0 to Min(High(AAdj), High(D.AdjNames)) do V[D.AdjBase + I] := AAdj[I];
  for I := 0 to High(D.Guides) do V[D.Guides[I].Dest] := EvalGuide(D.Guides[I], V);
  // 文字の枠
  ARes.HasTextRect := D.HasRect;
  if D.HasRect then
    ARes.TextRect := CsRectF(Val(D.RectL), Val(D.RectT), Val(D.RectR), Val(D.RectB))
  else
    ARes.TextRect := CsRectF(0, 0, W, H);
  // 接続点
  SetLength(ARes.Cxns, Length(D.Cxns));
  for I := 0 to High(D.Cxns) do
  begin
    ARes.Cxns[I].X := Val(D.Cxns[I].X);
    ARes.Cxns[I].Y := Val(D.Cxns[I].Y);
    ARes.Cxns[I].Ang := Val(D.Cxns[I].Ang) / 60000;
  end;
  // つまみ
  SetLength(ARes.Handles, Length(D.Handles));
  for I := 0 to High(D.Handles) do
  begin
    HD := D.Handles[I];
    with ARes.Handles[I] do
    begin
      Polar := HD.Polar;
      X := Val(HD.PX);
      Y := Val(HD.PY);
      AdjX := HD.GdRef[0];
      AdjY := HD.GdRef[1];
      MinX := ValOr(HD.MinV[0], 0);
      MaxX := ValOr(HD.MaxV[0], 0);
      MinY := ValOr(HD.MinV[1], 0);
      MaxY := ValOr(HD.MaxV[1], 0);
    end;
  end;
  // 線
  SetLength(ARes.Paths, Length(D.Paths));
  for I := 0 to High(D.Paths) do
  begin
    Sx := 1; Sy := 1;
    if D.Paths[I].PW >= 0 then begin Pw := Val(D.Paths[I].PW); if Pw > 0 then Sx := W / Pw; end;
    if D.Paths[I].PH >= 0 then begin Ph := Val(D.Paths[I].PH); if Ph > 0 then Sy := H / Ph; end;
    Cm := nil;
    N := 0;
    Cx := 0; Cy := 0;
    for J := 0 to High(D.Paths[I].Cmds) do
      with D.Paths[I].Cmds[J] do
        case Kind of
          'M':
            begin
              Cx := Val(Arg[0]) * Sx; Cy := Val(Arg[1]) * Sy;
              AddCmd(Cm, N, pcMove, Cx, Cy, 0, 0, 0, 0);
            end;
          'L':
            begin
              Cx := Val(Arg[0]) * Sx; Cy := Val(Arg[1]) * Sy;
              AddCmd(Cm, N, pcLine, Cx, Cy, 0, 0, 0, 0);
            end;
          'A':
            begin
              AddArc(Cm, N, Cx, Cy, Val(Arg[0]) * Sx, Val(Arg[1]) * Sy, Ang(Val(Arg[2])), Ang(Val(Arg[3])), Ex, Ey);
              Cx := Ex; Cy := Ey;
            end;
          'Q':
            begin
              // 2 次の曲線を、3 次に直す
              AddCmd(Cm, N, pcCubic,
                Cx + 2 / 3 * (Val(Arg[0]) * Sx - Cx), Cy + 2 / 3 * (Val(Arg[1]) * Sy - Cy),
                Val(Arg[2]) * Sx + 2 / 3 * (Val(Arg[0]) * Sx - Val(Arg[2]) * Sx),
                Val(Arg[3]) * Sy + 2 / 3 * (Val(Arg[1]) * Sy - Val(Arg[3]) * Sy),
                Val(Arg[2]) * Sx, Val(Arg[3]) * Sy);
              Cx := Val(Arg[2]) * Sx; Cy := Val(Arg[3]) * Sy;
            end;
          'U':
            begin
              AddCmd(Cm, N, pcCubic, Val(Arg[0]) * Sx, Val(Arg[1]) * Sy, Val(Arg[2]) * Sx, Val(Arg[3]) * Sy,
                Val(Arg[4]) * Sx, Val(Arg[5]) * Sy);
              Cx := Val(Arg[4]) * Sx; Cy := Val(Arg[5]) * Sy;
            end;
          'Z': AddCmd(Cm, N, pcClose, 0, 0, 0, 0, 0, 0);
        end;
    SetLength(Cm, N);
    ARes.Paths[I].Cmds := Cm;
    ARes.Paths[I].Fill := D.Paths[I].Fill;
    ARes.Paths[I].Stroke := D.Paths[I].Stroke;
  end;
end;

function CsGeomFillable(AIndex: Integer): Boolean;
var
  R: TCsGeomResult;
  I: Integer;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= CsGeomCount) then Exit;
  CsGeomEval(AIndex, 100, 100, [], R);
  for I := 0 to High(R.Paths) do
    if R.Paths[I].Fill <> gfNone then Exit(True);
end;

function CsGeomHasOpenLine(AIndex: Integer): Boolean;
var
  R: TCsGeomResult;
  I, J: Integer;
  Closed: Boolean;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= CsGeomCount) then Exit;
  CsGeomEval(AIndex, 100, 100, [], R);
  for I := 0 to High(R.Paths) do
  begin
    if (R.Paths[I].Fill <> gfNone) or not R.Paths[I].Stroke then Continue;
    Closed := False;
    for J := 0 to High(R.Paths[I].Cmds) do
      if R.Paths[I].Cmds[J].Kind = pcClose then Closed := True;
    if not Closed then Exit(True);
  end;
end;

function CsGeomShade(AColor: TGraphicsColor; AFill: TCsGeomFill): TGraphicsColor;
var
  R, G, B: Integer;

  function Dk(V: Integer; F: Double): Integer;
  begin
    Result := EnsureRange(Round(V * F), 0, 255);
  end;

  function Lt(V: Integer; F: Double): Integer;
  begin
    Result := EnsureRange(Round(V + (255 - V) * F), 0, 255);
  end;

begin
  if (AFill = gfNorm) or (AFill = gfNone) or (AColor = TGraphicsColor($1FFFFFFF)) then Exit(AColor);
  R := AColor and $FF;
  G := (AColor shr 8) and $FF;
  B := (AColor shr 16) and $FF;
  case AFill of
    gfDarken: begin R := Dk(R, 0.6); G := Dk(G, 0.6); B := Dk(B, 0.6); end;
    gfDarkenLess: begin R := Dk(R, 0.8); G := Dk(G, 0.8); B := Dk(B, 0.8); end;
    gfLighten: begin R := Lt(R, 0.4); G := Lt(G, 0.4); B := Lt(B, 0.4); end;
    gfLightenLess: begin R := Lt(R, 0.2); G := Lt(G, 0.2); B := Lt(B, 0.2); end;
  end;
  Result := TGraphicsColor(R or (G shl 8) or (B shl 16));
end;

var
  I: Integer;

finalization
  for I := 0 to High(Defs) do Defs[I].Free;
end.
