{ uCRichText.pas ― 書式付きの文字の「中身」（TCRichText）。画面を持たない（docs\TCRichEdit_Design.md の 2〜5 章）。

  文書 = 段落の並び。段落 = 横の配置と、まとまり（run）の並び。まとまり = 文字（UTF-8）と文字の書式。
  位置は「段落の番号」と「段落の中の文字の番号（コードポイントの数）」の組。
  測る（文字の幅・高さ）は、使う側が TCRtMeasurer を作って渡す。描くのも使う側（このユニットは、行と断片の位置を返すだけ）。

  編集は、段落を「1 文字ずつの並び（セル）」にして行い、終わったら、書式が同じ隣どうしを 1 つのまとまりにして戻す。
  元に戻すは、文書の全体の写しを取る（図形の文字ほどの量を想定）。続けて打った文字は、1 回にまとめる。
  幅は、1 文字ずつ測った幅の合計（字の組み合わせによる詰めは見ない）。 }
unit uCRichText;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser, LazUTF8;

type
  TCRtTri = (rtUnset, rtOff, rtOn);                          // 指定なし（文書の既定を使う）・なし・あり
  TCRtUnder = (ruUnset, ruNone, ruSingle, ruDouble);
  TCRtScript = (rsUnset, rsNormal, rsSuper, rsSub);
  TCRtAlign = (raLeft, raCenter, raRight);
  TCRtItem = (riName, riSize, riBold, riItalic, riUnderline, riStrike, riScript, riColor);
  TCRtItems = set of TCRtItem;

  { 文字の書式。どの項目も「指定なし」を持てる（Default(TCRtFormat) は、全部が指定なし）。
    書式をかける（ApplyFormat）ときの「かける内容」にも使い、指定のある項目だけが効く }
  TCRtFormat = record
    Name: string;                                            // '' は指定なし
    Size: Double;                                            // ポイント。0 は指定なし
    Bold, Italic, Strike: TCRtTri;
    Underline: TCRtUnder;
    Script: TCRtScript;
    HasColor: Boolean;
    Color: LongInt;
  end;

  TCRtRun = record
    Text: string;                                            // 改行を含まない
    Fmt: TCRtFormat;
  end;
  TCRtRuns = array of TCRtRun;

  TCRtPara = record
    Align: TCRtAlign;
    Runs: TCRtRuns;
    EndFmt: TCRtFormat;                                      // 文字がない段落で、次に打つ文字の書式
  end;
  TCRtParas = array of TCRtPara;

  TCRtPos = record
    Para, Ofs: Integer;
  end;

  { 測る。F は、全項目が決まった書式（文書の既定を重ねたもの。上付き・下付きは、大きさを 0.65 倍にして渡す） }
  TCRtMeasurer = class
  public
    function CharWidth(const ACh: string; const F: TCRtFormat): Double; virtual; abstract;
    function Ascent(const F: TCRtFormat): Double; virtual; abstract;
    function Descent(const F: TCRtFormat): Double; virtual; abstract;
  end;

  { 割り付けの結果 }
  TCRtFrag = record
    Text: string;
    Fmt: TCRtFormat;                                         // 全項目が決まった書式
    X, W: Double;                                            // 割り付けの左端からの位置
    StartOfs, EndOfs: Integer;                               // 段落の中の文字の番号（組み中の文字を含めた「見える」番号）
    Comp: Boolean;                                           // 組み中の文字
  end;
  TCRtLine = record
    Para, StartOfs, EndOfs: Integer;
    Top, Baseline, Height, Width, X0: Double;                // Width は、行末の空白を含む。X0 は、配置による左の空き
    CellX: array of Double;                                  // セルの境目の x（StartOfs〜EndOfs。割り付けの左端から）
    Frags: array of TCRtFrag;
  end;

  TCRtSnap = record
    Paras: TCRtParas;
    Anchor, Caret: TCRtPos;
  end;

  TCRichText = class
  private
    FParas: TCRtParas;
    FAnchor, FCaret: TCRtPos;
    FDefault: TCRtFormat;
    FMeasurer: TCRtMeasurer;
    FWidth: Double;
    FWrap: Boolean;
    FLines: array of TCRtLine;
    FLayoutOK: Boolean;
    FTotalH: Double;
    FGoalX: Double;
    FHasGoal: Boolean;
    FPending: TCRtFormat;
    FHasPending: Boolean;
    FUndo, FRedo: array of TCRtSnap;
    FTyping: Boolean;
    FTypingEnd: TCRtPos;
    FComposing: Boolean;
    FComp: string;
    FCompCur: Integer;
    FOnChange, FOnSelChange: TNotifyEvent;
    FUpdate: Integer;
    FChanged, FSelChanged: Boolean;
    procedure Changed;
    procedure SelChanged;
    procedure Snap(ACoalesce: Boolean);
    procedure SetDefault(const AValue: TCRtFormat);
    procedure SetMeasurer(AValue: TCRtMeasurer);
    procedure SetWidth(AValue: Double);
    procedure SetWrap(AValue: Boolean);
    function GetText: string;
    procedure SetText(const AValue: string);
    function GetJson: string;
    procedure SetJson(const AValue: string);
    function GetSelStart: TCRtPos;
    function GetSelEnd: TCRtPos;
    function BaseFmtAt(const P: TCRtPos): TCRtFormat;
    function TypingFmt: TCRtFormat;
    procedure ReplaceRange(const A, B: TCRtPos; const AFrag: TCRtParas);
    function ClampPos(const P: TCRtPos): TCRtPos;
    procedure SetCaretOnly(const P: TCRtPos; AExtend: Boolean);
    function ViewOfs(const P: TCRtPos): Integer;
    function DocOfs(APara, AView: Integer): Integer;
    procedure Layout;
    function LineIndexOf(const P: TCRtPos): Integer;
    procedure Edited;
  public
    constructor Create;
    procedure Assign(ASource: TCRichText);
    { ---- 文書 ---- }
    function ParaCount: Integer;
    function Para(AIndex: Integer): TCRtPara;
    function ParaLength(AIndex: Integer): Integer;                    // 段落の文字の数（コードポイント）
    property Text: string read GetText write SetText;                 // 段落を改行（#10）でつないだ文字。入れるときは、#13#10・#13 も改行
    property Json: string read GetJson write SetJson;
    property DefaultFormat: TCRtFormat read FDefault write SetDefault;
    function Resolved(const F: TCRtFormat): TCRtFormat;               // 文書の既定を重ねて、全項目を決める
    { ---- 選び ---- }
    property Caret: TCRtPos read FCaret;
    property Anchor: TCRtPos read FAnchor;
    property SelStart: TCRtPos read GetSelStart;
    property SelEnd: TCRtPos read GetSelEnd;
    function HasSel: Boolean;
    procedure SetSel(const AAnchor, ACaret: TCRtPos);
    procedure SelectAll;
    procedure SelectWordAt(const P: TCRtPos);
    procedure SelectParaAt(const P: TCRtPos);
    function SelText: string;
    function SelJson: string;
    { ---- カーソル ---- }
    procedure MoveLeft(AExtend: Boolean = False);
    procedure MoveRight(AExtend: Boolean = False);
    procedure MoveHome(AExtend: Boolean = False);                     // 行の頭
    procedure MoveEnd(AExtend: Boolean = False);
    procedure MoveDocHome(AExtend: Boolean = False);
    procedure MoveDocEnd(AExtend: Boolean = False);
    procedure MoveWordLeft(AExtend: Boolean = False);
    procedure MoveWordRight(AExtend: Boolean = False);
    procedure MoveUp(AExtend: Boolean = False);
    procedure MoveDown(AExtend: Boolean = False);
    procedure MovePage(ALines: Integer; AExtend: Boolean = False);    // ALines 行だけ上下へ（負は上）
    { ---- 編集 ---- }
    procedure InsertText(const S: string; ATyping: Boolean = False);  // 選びがあれば置き換える。ATyping は、続けた入力を 1 回の元に戻すにまとめる
    procedure Backspace;
    procedure DeleteForward;
    procedure DeleteWordLeft;
    procedure DeleteWordRight;
    procedure DeleteSel;
    procedure PasteJson(const AJson: string);                         // 自前の書式付きの形。読めなければ、何もしない
    function CanPasteJson(const AJson: string): Boolean;
    procedure Clear;
    { ---- 書式 ---- }
    procedure ApplyFormat(const APatch: TCRtFormat);                  // 選びがあれば選び、なければ次に打つ文字
    procedure SetAlign(AAlign: TCRtAlign);                            // カーソルのある段落（範囲があれば、範囲の段落の全部）
    function FormatState(out AMixed: TCRtItems): TCRtFormat;          // 選び（なければカーソル）の書式。全部同じ項目はその値、混ざる項目は AMixed に
    function AlignState: TCRtAlign;
    { ---- 元に戻す ---- }
    function CanUndo: Boolean;
    function CanRedo: Boolean;
    procedure Undo;
    procedure Redo;
    procedure ClearUndo;
    procedure BeginUpdate;
    procedure EndUpdate;
    { ---- 日本語の入力（5 章）。組み中の文字は、文書に入れず、カーソルの位置に（割り付けの上で）見せる ---- }
    procedure SetComposition(const S: string; ACursor: Integer);
    procedure CommitComposition(const S: string);
    procedure CancelComposition;
    property Composing: Boolean read FComposing;
    property CompText: string read FComp;
    { ---- 割り付け（3 章） ---- }
    property Measurer: TCRtMeasurer read FMeasurer write SetMeasurer;
    property LayoutWidth: Double read FWidth write SetWidth;
    property Wrap: Boolean read FWrap write SetWrap;
    function LineCount: Integer;
    function Line(AIndex: Integer): TCRtLine;
    function TotalHeight: Double;
    function PosToPoint(const P: TCRtPos; out X, Y, H: Double): Boolean;      // カーソルの位置（Y は行の上端、H は行の高さ）
    function PointToPos(X, Y: Double): TCRtPos;
    { ---- 知らせ ---- }
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnSelChange: TNotifyEvent read FOnSelChange write FOnSelChange;
  end;

function CRtPos(APara, AOfs: Integer): TCRtPos;
function CRtComparePos(const A, B: TCRtPos): Integer;
function CRtMerge(const ABase, AOver: TCRtFormat): TCRtFormat;
function CRtSameFormat(const A, B: TCRtFormat): Boolean;
function CRtItemsDiffer(const A, B: TCRtFormat): TCRtItems;
function CRtNoFormat: TCRtFormat;

implementation

const
  ScriptScale = 0.65;         // 上付き・下付きの大きさ

function CRtPos(APara, AOfs: Integer): TCRtPos;
begin
  Result.Para := APara;
  Result.Ofs := AOfs;
end;

function CRtComparePos(const A, B: TCRtPos): Integer;
begin
  if A.Para <> B.Para then Result := Sign(A.Para - B.Para) else Result := Sign(A.Ofs - B.Ofs);
end;

function CRtNoFormat: TCRtFormat;
begin
  Result := Default(TCRtFormat);
end;

function CRtMerge(const ABase, AOver: TCRtFormat): TCRtFormat;
begin
  Result := ABase;
  if AOver.Name <> '' then Result.Name := AOver.Name;
  if AOver.Size > 0 then Result.Size := AOver.Size;
  if AOver.Bold <> rtUnset then Result.Bold := AOver.Bold;
  if AOver.Italic <> rtUnset then Result.Italic := AOver.Italic;
  if AOver.Strike <> rtUnset then Result.Strike := AOver.Strike;
  if AOver.Underline <> ruUnset then Result.Underline := AOver.Underline;
  if AOver.Script <> rsUnset then Result.Script := AOver.Script;
  if AOver.HasColor then begin Result.HasColor := True; Result.Color := AOver.Color; end;
end;

function CRtSameFormat(const A, B: TCRtFormat): Boolean;
begin
  Result := (A.Name = B.Name) and (A.Size = B.Size) and (A.Bold = B.Bold) and (A.Italic = B.Italic) and
    (A.Strike = B.Strike) and (A.Underline = B.Underline) and (A.Script = B.Script) and (A.HasColor = B.HasColor) and
    ((not A.HasColor) or (A.Color = B.Color));
end;

function CRtItemsDiffer(const A, B: TCRtFormat): TCRtItems;
begin
  Result := [];
  if A.Name <> B.Name then Include(Result, riName);
  if A.Size <> B.Size then Include(Result, riSize);
  if A.Bold <> B.Bold then Include(Result, riBold);
  if A.Italic <> B.Italic then Include(Result, riItalic);
  if A.Underline <> B.Underline then Include(Result, riUnderline);
  if A.Strike <> B.Strike then Include(Result, riStrike);
  if A.Script <> B.Script then Include(Result, riScript);
  if (A.HasColor <> B.HasColor) or (A.HasColor and (A.Color <> B.Color)) then Include(Result, riColor);
end;

{ ---------- 文字（コードポイント）の道具 ---------- }

type
  TCell = record
    Ch: string;                                              // 1 コードポイントの UTF-8
    Fmt: TCRtFormat;
  end;
  TCells = array of TCell;

function Cp(const ACh: string): Cardinal;
var
  L: Integer;
begin
  if ACh = '' then Exit(0);
  Result := UTF8CodepointToUnicode(PChar(ACh), L);
end;

function IsWide(C: Cardinal): Boolean;
begin
  Result := ((C >= $2E80) and (C <= $9FFF)) or ((C >= $AC00) and (C <= $D7AF)) or ((C >= $F900) and (C <= $FAFF)) or
    ((C >= $FF00) and (C <= $FFEF)) or ((C >= $20000) and (C <= $3FFFF)) or (C = $2026) or (C = $2025);
end;

const
  HeadProhibited = '、。，．）」』】〉》・ー！？：；｝］〕”’ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮゝゞヽヾ々…‥゛゜)],.!?;:';
  TailProhibited = '（「『【〈《｛［〔“‘([';

function InSet(const ASet, ACh: string): Boolean;
begin
  Result := (ACh <> '') and (Pos(ACh, ASet) > 0);
end;

{ 語の種類：0 空白・1 英数字・2 ひらがな・3 カタカナ・4 漢字・5 そのほか（記号） }
function CharKind(const ACh: string): Integer;
var
  C: Cardinal;
begin
  C := Cp(ACh);
  if (C = 32) or (C = 9) or (C = $3000) or (C = $A0) then Exit(0);
  if C < 128 then
  begin
    if ((C >= 48) and (C <= 57)) or ((C >= 65) and (C <= 90)) or ((C >= 97) and (C <= 122)) or (C = 95) then Exit(1);
    Exit(5);
  end;
  if (C >= $3040) and (C <= $309F) then Exit(2);
  if ((C >= $30A0) and (C <= $30FF)) or ((C >= $FF66) and (C <= $FF9F)) then Exit(3);
  if ((C >= $4E00) and (C <= $9FFF)) or ((C >= $3400) and (C <= $4DBF)) or ((C >= $20000) and (C <= $3FFFF)) or (C = $3005) then Exit(4);
  if (C >= $FF10) and (C <= $FF5A) and not ((C >= $FF1A) and (C <= $FF20)) and not ((C >= $FF3B) and (C <= $FF40)) then Exit(1);
  if (C >= $3000) and (C <= $303F) then Exit(5);
  if IsWide(C) then Exit(5);
  Result := 1;                                               // ほかの文字（アクセントの付いた字など）
end;

function SplitCp(const S: string): TStringArray;
var
  I, L, N: Integer;
begin
  Result := nil;
  I := 1;
  while I <= Length(S) do
  begin
    L := UTF8CodepointSize(PChar(@S[I]));
    if L < 1 then L := 1;
    if I + L - 1 > Length(S) then L := Length(S) - I + 1;
    N := Length(Result);
    SetLength(Result, N + 1);
    Result[N] := Copy(S, I, L);
    Inc(I, L);
  end;
end;

function CellsOf(const P: TCRtPara): TCells;
var
  K, J, N: Integer;
  A: TStringArray;
begin
  Result := nil;
  for K := 0 to High(P.Runs) do
  begin
    A := SplitCp(P.Runs[K].Text);
    N := Length(Result);
    SetLength(Result, N + Length(A));
    for J := 0 to High(A) do
    begin
      Result[N + J].Ch := A[J];
      Result[N + J].Fmt := P.Runs[K].Fmt;
    end;
  end;
end;

function RunsOf(const ACells: TCells): TCRtRuns;
var
  K, N: Integer;
begin
  Result := nil;
  for K := 0 to High(ACells) do
  begin
    N := Length(Result);
    if (N > 0) and CRtSameFormat(Result[N - 1].Fmt, ACells[K].Fmt) then
      Result[N - 1].Text := Result[N - 1].Text + ACells[K].Ch
    else
    begin
      SetLength(Result, N + 1);
      Result[N].Text := ACells[K].Ch;
      Result[N].Fmt := ACells[K].Fmt;
    end;
  end;
end;

function JoinCells(const A, B: TCells): TCells;
var
  K: Integer;
begin
  SetLength(Result, Length(A) + Length(B));
  for K := 0 to High(A) do Result[K] := A[K];
  for K := 0 to High(B) do Result[Length(A) + K] := B[K];
end;

function CopyRuns(const R: TCRtRuns): TCRtRuns;
var
  K: Integer;
begin
  SetLength(Result, Length(R));
  for K := 0 to High(R) do Result[K] := R[K];
end;

function CloneParas(const A: TCRtParas): TCRtParas;
var
  K: Integer;
begin
  SetLength(Result, Length(A));
  for K := 0 to High(A) do
  begin
    Result[K] := A[K];
    Result[K].Runs := CopyRuns(A[K].Runs);
  end;
end;

function NewPara(AAlign: TCRtAlign): TCRtPara;
begin
  Result := Default(TCRtPara);
  Result.Align := AAlign;
end;

function SplitLines(const S: string): TStringArray;
var
  T: string;
begin
  T := StringReplace(S, #13#10, #10, [rfReplaceAll]);
  T := StringReplace(T, #13, #10, [rfReplaceAll]);
  Result := T.Split([#10]);
end;

{ 文字列を、段落の並び（全部同じ書式・配置）にする }
function TextToFrag(const S: string; const AFmt: TCRtFormat; AAlign: TCRtAlign): TCRtParas;
var
  A: TStringArray;
  K: Integer;
begin
  A := SplitLines(S);
  SetLength(Result, Length(A));
  for K := 0 to High(A) do
  begin
    Result[K] := NewPara(AAlign);
    Result[K].EndFmt := AFmt;
    if A[K] <> '' then
    begin
      SetLength(Result[K].Runs, 1);
      Result[K].Runs[0].Text := A[K];
      Result[K].Runs[0].Fmt := AFmt;
    end;
  end;
end;

{ 範囲 A〜B（A ≤ B）を、段落の並びにして取り出す（先頭と末尾の段落は、範囲の分だけ） }
function ExtractRange(const AParas: TCRtParas; const A, B: TCRtPos): TCRtParas;
var
  I, From, To_: Integer;
  C, Cut: TCells;
begin
  Result := nil;
  SetLength(Result, B.Para - A.Para + 1);
  for I := A.Para to B.Para do
  begin
    C := CellsOf(AParas[I]);
    if I = A.Para then From := A.Ofs else From := 0;
    if I = B.Para then To_ := B.Ofs else To_ := Length(C);
    Cut := Copy(C, From, Max(0, To_ - From));
    Result[I - A.Para] := NewPara(AParas[I].Align);
    Result[I - A.Para].Runs := RunsOf(Cut);
    Result[I - A.Para].EndFmt := AParas[I].EndFmt;
  end;
end;

{ ---------- JSON ---------- }

procedure FmtToJson(const F: TCRtFormat; Result: TJSONObject);
begin
  if F.Name <> '' then Result.Add('f', F.Name);
  if F.Size > 0 then Result.Add('z', F.Size);
  if F.Bold <> rtUnset then Result.Add('b', Ord(F.Bold) - 1);
  if F.Italic <> rtUnset then Result.Add('i', Ord(F.Italic) - 1);
  if F.Underline <> ruUnset then Result.Add('u', Ord(F.Underline) - 1);
  if F.Strike <> rtUnset then Result.Add('s', Ord(F.Strike) - 1);
  if F.Script <> rsUnset then Result.Add('sc', Ord(F.Script) - 1);
  if F.HasColor then Result.Add('c', F.Color);
end;

procedure JsonToFmt(AObj: TJSONObject; out F: TCRtFormat);
begin
  F := CRtNoFormat;
  F.Name := AObj.Get('f', '');
  F.Size := Max(0, AObj.Get('z', 0.0));
  if AObj.IndexOfName('b') >= 0 then F.Bold := TCRtTri(EnsureRange(AObj.Get('b', 0), 0, 1) + 1);
  if AObj.IndexOfName('i') >= 0 then F.Italic := TCRtTri(EnsureRange(AObj.Get('i', 0), 0, 1) + 1);
  if AObj.IndexOfName('s') >= 0 then F.Strike := TCRtTri(EnsureRange(AObj.Get('s', 0), 0, 1) + 1);
  if AObj.IndexOfName('u') >= 0 then F.Underline := TCRtUnder(EnsureRange(AObj.Get('u', 0), 0, 2) + 1);
  if AObj.IndexOfName('sc') >= 0 then F.Script := TCRtScript(EnsureRange(AObj.Get('sc', 0), 0, 2) + 1);
  if AObj.IndexOfName('c') >= 0 then begin F.HasColor := True; F.Color := AObj.Get('c', 0); end;
end;

function ParasToJson(const A: TCRtParas): string;
var
  Root, PO, RO, Ef: TJSONObject;
  Arr, RA: TJSONArray;
  I, K: Integer;
begin
  Root := TJSONObject.Create;
  try
    Arr := TJSONArray.Create;
    for I := 0 to High(A) do
    begin
      PO := TJSONObject.Create;
      if A[I].Align <> raLeft then PO.Add('a', Ord(A[I].Align));
      RA := TJSONArray.Create;
      for K := 0 to High(A[I].Runs) do
      begin
        RO := TJSONObject.Create;
        RO.Add('t', A[I].Runs[K].Text);
        FmtToJson(A[I].Runs[K].Fmt, RO);
        RA.Add(RO);
      end;
      PO.Add('r', RA);
      Ef := TJSONObject.Create;
      FmtToJson(A[I].EndFmt, Ef);
      if Ef.Count > 0 then PO.Add('e', Ef) else Ef.Free;
      Arr.Add(PO);
    end;
    Root.Add('paras', Arr);
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

{ JSON から段落の並びを作る。読めなければ False }
function JsonToParas(const AJson: string; out A: TCRtParas): Boolean;
var
  D: TJSONData;
  Arr, RA: TJSONArray;
  PO, RO: TJSONObject;
  I, K: Integer;
  Tx: string;
begin
  Result := False;
  A := nil;
  try
    D := GetJSON(AJson);
  except
    Exit;
  end;
  try
    if not (D is TJSONObject) then Exit;
    Arr := TJSONObject(D).Find('paras', jtArray) as TJSONArray;
    if (Arr = nil) or (Arr.Count = 0) then Exit;
    SetLength(A, Arr.Count);
    for I := 0 to Arr.Count - 1 do
    begin
      A[I] := NewPara(raLeft);
      if not (Arr.Items[I] is TJSONObject) then Continue;
      PO := TJSONObject(Arr.Items[I]);
      A[I].Align := TCRtAlign(EnsureRange(PO.Get('a', 0), 0, 2));
      RA := PO.Find('r', jtArray) as TJSONArray;
      if RA <> nil then
        for K := 0 to RA.Count - 1 do
        begin
          if not (RA.Items[K] is TJSONObject) then Continue;
          RO := TJSONObject(RA.Items[K]);
          Tx := StringReplace(StringReplace(RO.Get('t', ''), #13, '', [rfReplaceAll]), #10, '', [rfReplaceAll]);
          if Tx = '' then Continue;
          SetLength(A[I].Runs, Length(A[I].Runs) + 1);
          A[I].Runs[High(A[I].Runs)].Text := Tx;
          JsonToFmt(RO, A[I].Runs[High(A[I].Runs)].Fmt);
        end;
      if PO.Find('e', jtObject) <> nil then JsonToFmt(PO.Find('e', jtObject) as TJSONObject, A[I].EndFmt);
      A[I].Runs := RunsOf(CellsOf(A[I]));                    // 隣どうしで書式が同じなら、まとめる
    end;
    Result := True;
  finally
    D.Free;
  end;
end;

{ ---------- TCRichText ---------- }

constructor TCRichText.Create;
begin
  inherited Create;
  FDefault.Name := 'sans-serif';
  FDefault.Size := 11;
  FDefault.Bold := rtOff;
  FDefault.Italic := rtOff;
  FDefault.Strike := rtOff;
  FDefault.Underline := ruNone;
  FDefault.Script := rsNormal;
  FDefault.HasColor := True;
  FDefault.Color := 0;
  FWrap := True;
  SetLength(FParas, 1);
  FParas[0] := NewPara(raLeft);
end;

procedure TCRichText.Assign(ASource: TCRichText);
begin
  FParas := CloneParas(ASource.FParas);
  FDefault := ASource.FDefault;
  FAnchor := ASource.FAnchor;
  FCaret := ASource.FCaret;
  FHasPending := False;
  Changed;
end;

procedure TCRichText.Changed;
begin
  FLayoutOK := False;
  if FUpdate > 0 then begin FChanged := True; Exit; end;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TCRichText.SelChanged;
begin
  if FUpdate > 0 then begin FSelChanged := True; Exit; end;
  if Assigned(FOnSelChange) then FOnSelChange(Self);
end;

{ 編集のあとの共通の後始末 }
procedure TCRichText.Edited;
begin
  FHasPending := False;
  FHasGoal := False;
  Changed;
  SelChanged;
end;

procedure TCRichText.BeginUpdate;
begin
  Inc(FUpdate);
end;

procedure TCRichText.EndUpdate;
begin
  if FUpdate > 0 then Dec(FUpdate);
  if FUpdate = 0 then
  begin
    if FChanged then begin FChanged := False; if Assigned(FOnChange) then FOnChange(Self); end;
    if FSelChanged then begin FSelChanged := False; if Assigned(FOnSelChange) then FOnSelChange(Self); end;
  end;
end;

procedure TCRichText.SetDefault(const AValue: TCRtFormat);
begin
  FDefault := AValue;
  Changed;
end;

procedure TCRichText.SetMeasurer(AValue: TCRtMeasurer);
begin
  FMeasurer := AValue;
  FLayoutOK := False;
end;

procedure TCRichText.SetWidth(AValue: Double);
begin
  if FWidth = AValue then Exit;
  FWidth := AValue;
  FLayoutOK := False;
end;

procedure TCRichText.SetWrap(AValue: Boolean);
begin
  if FWrap = AValue then Exit;
  FWrap := AValue;
  FLayoutOK := False;
end;

function TCRichText.Resolved(const F: TCRtFormat): TCRtFormat;
begin
  Result := CRtMerge(FDefault, F);
  if Result.Name = '' then Result.Name := 'sans-serif';
  if Result.Size <= 0 then Result.Size := 11;
  if Result.Bold = rtUnset then Result.Bold := rtOff;
  if Result.Italic = rtUnset then Result.Italic := rtOff;
  if Result.Strike = rtUnset then Result.Strike := rtOff;
  if Result.Underline = ruUnset then Result.Underline := ruNone;
  if Result.Script = rsUnset then Result.Script := rsNormal;
  if not Result.HasColor then begin Result.HasColor := True; Result.Color := 0; end;
end;

{ ---- 文書 ---- }

function TCRichText.ParaCount: Integer;
begin
  Result := Length(FParas);
end;

function TCRichText.Para(AIndex: Integer): TCRtPara;
begin
  Result := FParas[AIndex];
  Result.Runs := CopyRuns(FParas[AIndex].Runs);
end;

function TCRichText.ParaLength(AIndex: Integer): Integer;
var
  K: Integer;
begin
  Result := 0;
  for K := 0 to High(FParas[AIndex].Runs) do Inc(Result, UTF8Length(FParas[AIndex].Runs[K].Text));
end;

function TCRichText.GetText: string;
var
  I, K: Integer;
begin
  Result := '';
  for I := 0 to High(FParas) do
  begin
    if I > 0 then Result := Result + #10;
    for K := 0 to High(FParas[I].Runs) do Result := Result + FParas[I].Runs[K].Text;
  end;
end;

procedure TCRichText.SetText(const AValue: string);
begin
  Snap(False);
  FParas := TextToFrag(AValue, CRtNoFormat, raLeft);
  FAnchor := CRtPos(0, 0);
  FCaret := FAnchor;
  FComposing := False;
  FComp := '';
  Edited;
end;

function TCRichText.GetJson: string;
begin
  Result := ParasToJson(FParas);
end;

procedure TCRichText.SetJson(const AValue: string);
var
  P: TCRtParas;
begin
  if not JsonToParas(AValue, P) then Exit;
  Snap(False);
  FParas := P;
  FAnchor := CRtPos(0, 0);
  FCaret := FAnchor;
  FComposing := False;
  FComp := '';
  Edited;
end;

{ ---- 選び ---- }

function TCRichText.ClampPos(const P: TCRtPos): TCRtPos;
begin
  Result.Para := EnsureRange(P.Para, 0, High(FParas));
  Result.Ofs := EnsureRange(P.Ofs, 0, ParaLength(Result.Para));
end;

function TCRichText.HasSel: Boolean;
begin
  Result := CRtComparePos(FAnchor, FCaret) <> 0;
end;

function TCRichText.GetSelStart: TCRtPos;
begin
  if CRtComparePos(FAnchor, FCaret) <= 0 then Result := FAnchor else Result := FCaret;
end;

function TCRichText.GetSelEnd: TCRtPos;
begin
  if CRtComparePos(FAnchor, FCaret) <= 0 then Result := FCaret else Result := FAnchor;
end;

procedure TCRichText.SetSel(const AAnchor, ACaret: TCRtPos);
begin
  FAnchor := ClampPos(AAnchor);
  FCaret := ClampPos(ACaret);
  FHasPending := False;
  FTyping := False;
  FHasGoal := False;
  SelChanged;
end;

procedure TCRichText.SelectAll;
begin
  SetSel(CRtPos(0, 0), CRtPos(High(FParas), ParaLength(High(FParas))));
end;

procedure TCRichText.SelectWordAt(const P: TCRtPos);
var
  Q: TCRtPos;
  C: TCells;
  K, A, B: Integer;
begin
  Q := ClampPos(P);
  C := CellsOf(FParas[Q.Para]);
  if Length(C) = 0 then begin SetSel(Q, Q); Exit; end;
  K := Min(Q.Ofs, High(C));
  A := K;
  B := K + 1;
  while (A > 0) and (CharKind(C[A - 1].Ch) = CharKind(C[K].Ch)) do Dec(A);
  while (B < Length(C)) and (CharKind(C[B].Ch) = CharKind(C[K].Ch)) do Inc(B);
  SetSel(CRtPos(Q.Para, A), CRtPos(Q.Para, B));
end;

procedure TCRichText.SelectParaAt(const P: TCRtPos);
var
  Q: TCRtPos;
begin
  Q := ClampPos(P);
  SetSel(CRtPos(Q.Para, 0), CRtPos(Q.Para, ParaLength(Q.Para)));
end;

function TCRichText.SelText: string;
var
  F: TCRtParas;
  I, K: Integer;
begin
  Result := '';
  if not HasSel then Exit;
  F := ExtractRange(FParas, GetSelStart, GetSelEnd);
  for I := 0 to High(F) do
  begin
    if I > 0 then Result := Result + #10;
    for K := 0 to High(F[I].Runs) do Result := Result + F[I].Runs[K].Text;
  end;
end;

function TCRichText.SelJson: string;
begin
  Result := '';
  if HasSel then Result := ParasToJson(ExtractRange(FParas, GetSelStart, GetSelEnd));
end;

{ ---- 元に戻す ---- }

procedure TCRichText.Snap(ACoalesce: Boolean);
var
  N: Integer;
begin
  if ACoalesce and FTyping and (CRtComparePos(FCaret, FTypingEnd) = 0) and not HasSel then Exit;
  N := Length(FUndo);
  SetLength(FUndo, N + 1);
  FUndo[N].Paras := CloneParas(FParas);
  FUndo[N].Anchor := FAnchor;
  FUndo[N].Caret := FCaret;
  if Length(FUndo) > 200 then Delete(FUndo, 0, 1);
  FRedo := nil;
  FTyping := False;
end;

function TCRichText.CanUndo: Boolean;
begin
  Result := Length(FUndo) > 0;
end;

function TCRichText.CanRedo: Boolean;
begin
  Result := Length(FRedo) > 0;
end;

procedure TCRichText.ClearUndo;
begin
  FUndo := nil;
  FRedo := nil;
  FTyping := False;
end;

procedure TCRichText.Undo;
var
  S: TCRtSnap;
  N: Integer;
begin
  if not CanUndo then Exit;
  N := Length(FRedo);
  SetLength(FRedo, N + 1);
  FRedo[N].Paras := CloneParas(FParas);
  FRedo[N].Anchor := FAnchor;
  FRedo[N].Caret := FCaret;
  S := FUndo[High(FUndo)];
  SetLength(FUndo, Length(FUndo) - 1);
  FParas := S.Paras;
  FAnchor := S.Anchor;
  FCaret := S.Caret;
  FTyping := False;
  Edited;
end;

procedure TCRichText.Redo;
var
  S: TCRtSnap;
  N: Integer;
begin
  if not CanRedo then Exit;
  N := Length(FUndo);
  SetLength(FUndo, N + 1);
  FUndo[N].Paras := CloneParas(FParas);
  FUndo[N].Anchor := FAnchor;
  FUndo[N].Caret := FCaret;
  S := FRedo[High(FRedo)];
  SetLength(FRedo, Length(FRedo) - 1);
  FParas := S.Paras;
  FAnchor := S.Anchor;
  FCaret := S.Caret;
  FTyping := False;
  Edited;
end;

{ ---- 編集の中心 ---- }

{ カーソルの位置で、次に打つ文字が受け継ぐ書式（直前の文字。段落の頭なら、最初の文字。文字がなければ EndFmt） }
function TCRichText.BaseFmtAt(const P: TCRtPos): TCRtFormat;
var
  C: TCells;
begin
  C := CellsOf(FParas[P.Para]);
  if Length(C) = 0 then Exit(FParas[P.Para].EndFmt);
  if P.Ofs > 0 then Result := C[Min(P.Ofs, Length(C)) - 1].Fmt else Result := C[0].Fmt;
end;

function TCRichText.TypingFmt: TCRtFormat;
begin
  Result := BaseFmtAt(FCaret);
  if FHasPending then Result := CRtMerge(Result, FPending);
end;

{ A〜B（A ≤ B）を、AFrag の段落の並びに置き換える（AFrag が空なら、消す）。カーソルは、入れたものの終わり }
procedure TCRichText.ReplaceRange(const A, B: TCRtPos; const AFrag: TCRtParas);
var
  CA, CB, Head, Tail, FC, Mid: TCells;
  NewP: TCRtParas;
  I, Cnt: Integer;
  Al: TCRtAlign;
  EF: TCRtFormat;
  EndPara, EndOfs: Integer;
begin
  CA := CellsOf(FParas[A.Para]);
  CB := CellsOf(FParas[B.Para]);
  Head := Copy(CA, 0, A.Ofs);
  Tail := Copy(CB, B.Ofs, Length(CB));
  Al := FParas[A.Para].Align;
  EF := FParas[A.Para].EndFmt;
  if Length(Head) > 0 then EF := Head[High(Head)].Fmt;
  NewP := nil;
  EndOfs := 0;
  if Length(AFrag) = 0 then
  begin
    SetLength(NewP, 1);
    NewP[0] := NewPara(Al);
    NewP[0].EndFmt := EF;
    NewP[0].Runs := RunsOf(JoinCells(Head, Tail));
    EndPara := A.Para;
    EndOfs := Length(Head);
  end
  else
  begin
    SetLength(NewP, Length(AFrag));
    for I := 0 to High(AFrag) do
    begin
      FC := CellsOf(AFrag[I]);
      if I = 0 then Mid := JoinCells(Head, FC) else Mid := FC;
      if I = High(AFrag) then
      begin
        EndOfs := Length(Mid);
        Mid := JoinCells(Mid, Tail);
      end;
      if I = 0 then NewP[I] := NewPara(Al) else NewP[I] := NewPara(AFrag[I].Align);
      NewP[I].EndFmt := AFrag[I].EndFmt;
      NewP[I].Runs := RunsOf(Mid);
    end;
    EndPara := A.Para + High(AFrag);
  end;
  { A.Para〜B.Para を NewP に差し替える }
  Cnt := B.Para - A.Para + 1;
  if Length(NewP) <> Cnt then
  begin
    if Length(NewP) > Cnt then
    begin
      SetLength(FParas, Length(FParas) + Length(NewP) - Cnt);
      for I := High(FParas) downto A.Para + Length(NewP) do FParas[I] := FParas[I - Length(NewP) + Cnt];
    end
    else
    begin
      for I := A.Para + Length(NewP) to High(FParas) - (Cnt - Length(NewP)) do FParas[I] := FParas[I + Cnt - Length(NewP)];
      SetLength(FParas, Length(FParas) - (Cnt - Length(NewP)));
    end;
  end;
  for I := 0 to High(NewP) do FParas[A.Para + I] := NewP[I];
  FCaret := CRtPos(EndPara, EndOfs);
  FAnchor := FCaret;
end;

procedure TCRichText.InsertText(const S: string; ATyping: Boolean);
var
  Fr: TCRtParas;
  Co: Boolean;
begin
  if S = '' then Exit;
  Co := ATyping and not HasSel and (UTF8Length(S) = 1) and (Pos(#10, S) = 0) and (Pos(#13, S) = 0);
  Snap(Co);
  Fr := TextToFrag(S, TypingFmt, FParas[GetSelStart.Para].Align);
  ReplaceRange(GetSelStart, GetSelEnd, Fr);
  Edited;
  FTyping := Co;
  FTypingEnd := FCaret;
end;

procedure TCRichText.DeleteSel;
begin
  if not HasSel then Exit;
  Snap(False);
  ReplaceRange(GetSelStart, GetSelEnd, nil);
  Edited;
end;

procedure TCRichText.Backspace;
begin
  if HasSel then begin DeleteSel; Exit; end;
  if (FCaret.Para = 0) and (FCaret.Ofs = 0) then Exit;
  Snap(False);
  if FCaret.Ofs > 0 then ReplaceRange(CRtPos(FCaret.Para, FCaret.Ofs - 1), FCaret, nil)
  else ReplaceRange(CRtPos(FCaret.Para - 1, ParaLength(FCaret.Para - 1)), FCaret, nil);
  Edited;
end;

procedure TCRichText.DeleteForward;
begin
  if HasSel then begin DeleteSel; Exit; end;
  if (FCaret.Para = High(FParas)) and (FCaret.Ofs = ParaLength(FCaret.Para)) then Exit;
  Snap(False);
  if FCaret.Ofs < ParaLength(FCaret.Para) then ReplaceRange(FCaret, CRtPos(FCaret.Para, FCaret.Ofs + 1), nil)
  else ReplaceRange(FCaret, CRtPos(FCaret.Para + 1, 0), nil);
  Edited;
end;

procedure TCRichText.DeleteWordLeft;
begin
  if HasSel then begin DeleteSel; Exit; end;
  MoveWordLeft(True);
  DeleteSel;
end;

procedure TCRichText.DeleteWordRight;
begin
  if HasSel then begin DeleteSel; Exit; end;
  MoveWordRight(True);
  DeleteSel;
end;

function TCRichText.CanPasteJson(const AJson: string): Boolean;
var
  P: TCRtParas;
begin
  Result := JsonToParas(AJson, P);
end;

procedure TCRichText.PasteJson(const AJson: string);
var
  P: TCRtParas;
begin
  if not JsonToParas(AJson, P) then Exit;
  Snap(False);
  ReplaceRange(GetSelStart, GetSelEnd, P);
  Edited;
end;

procedure TCRichText.Clear;
begin
  Text := '';
end;

{ ---- カーソル ---- }

procedure TCRichText.SetCaretOnly(const P: TCRtPos; AExtend: Boolean);
begin
  FCaret := ClampPos(P);
  if not AExtend then FAnchor := FCaret;
  FHasPending := False;
  FTyping := False;
  SelChanged;
end;

procedure TCRichText.MoveLeft(AExtend: Boolean);
begin
  FHasGoal := False;
  if HasSel and not AExtend then begin SetCaretOnly(GetSelStart, False); Exit; end;
  if FCaret.Ofs > 0 then SetCaretOnly(CRtPos(FCaret.Para, FCaret.Ofs - 1), AExtend)
  else if FCaret.Para > 0 then SetCaretOnly(CRtPos(FCaret.Para - 1, ParaLength(FCaret.Para - 1)), AExtend)
  else SetCaretOnly(FCaret, AExtend);
end;

procedure TCRichText.MoveRight(AExtend: Boolean);
begin
  FHasGoal := False;
  if HasSel and not AExtend then begin SetCaretOnly(GetSelEnd, False); Exit; end;
  if FCaret.Ofs < ParaLength(FCaret.Para) then SetCaretOnly(CRtPos(FCaret.Para, FCaret.Ofs + 1), AExtend)
  else if FCaret.Para < High(FParas) then SetCaretOnly(CRtPos(FCaret.Para + 1, 0), AExtend)
  else SetCaretOnly(FCaret, AExtend);
end;

{ カーソルのある行の番号。折り返しの境目（前の行の終わり＝次の行の頭）は、次の行 }
function TCRichText.LineIndexOf(const P: TCRtPos): Integer;
var
  K, V: Integer;
begin
  Result := -1;
  V := ViewOfs(P);
  for K := 0 to High(FLines) do
    if FLines[K].Para = P.Para then
    begin
      Result := K;
      if V < FLines[K].EndOfs then Exit;
    end
    else if Result >= 0 then Exit;
end;

procedure TCRichText.MoveHome(AExtend: Boolean);
var
  K: Integer;
begin
  FHasGoal := False;
  Layout;
  K := LineIndexOf(FCaret);
  if K < 0 then SetCaretOnly(CRtPos(FCaret.Para, 0), AExtend)
  else SetCaretOnly(CRtPos(FCaret.Para, DocOfs(FCaret.Para, FLines[K].StartOfs)), AExtend);
end;

procedure TCRichText.MoveEnd(AExtend: Boolean);
var
  K, E: Integer;
begin
  FHasGoal := False;
  Layout;
  K := LineIndexOf(FCaret);
  if K < 0 then SetCaretOnly(CRtPos(FCaret.Para, ParaLength(FCaret.Para)), AExtend)
  else
  begin
    E := DocOfs(FCaret.Para, FLines[K].EndOfs);
    { 折り返した行の終わりは、次の行の頭と同じ位置なので、1 つ手前（最後の行は、段落の終わり） }
    if (K < High(FLines)) and (FLines[K + 1].Para = FCaret.Para) then E := Max(DocOfs(FCaret.Para, FLines[K].StartOfs), E - 1);
    SetCaretOnly(CRtPos(FCaret.Para, E), AExtend);
  end;
end;

procedure TCRichText.MoveDocHome(AExtend: Boolean);
begin
  FHasGoal := False;
  SetCaretOnly(CRtPos(0, 0), AExtend);
end;

procedure TCRichText.MoveDocEnd(AExtend: Boolean);
begin
  FHasGoal := False;
  SetCaretOnly(CRtPos(High(FParas), ParaLength(High(FParas))), AExtend);
end;

procedure TCRichText.MoveWordLeft(AExtend: Boolean);
var
  C: TCells;
  K: Integer;
begin
  FHasGoal := False;
  if FCaret.Ofs = 0 then begin MoveLeft(AExtend); Exit; end;
  C := CellsOf(FParas[FCaret.Para]);
  K := FCaret.Ofs;
  while (K > 0) and (CharKind(C[K - 1].Ch) = 0) do Dec(K);
  if K > 0 then
  begin
    Dec(K);
    while (K > 0) and (CharKind(C[K - 1].Ch) = CharKind(C[K].Ch)) do Dec(K);
  end;
  SetCaretOnly(CRtPos(FCaret.Para, K), AExtend);
end;

procedure TCRichText.MoveWordRight(AExtend: Boolean);
var
  C: TCells;
  K, Kd: Integer;
begin
  FHasGoal := False;
  C := CellsOf(FParas[FCaret.Para]);
  if FCaret.Ofs >= Length(C) then begin MoveRight(AExtend); Exit; end;
  K := FCaret.Ofs;
  Kd := CharKind(C[K].Ch);
  if Kd <> 0 then
    while (K < Length(C)) and (CharKind(C[K].Ch) = Kd) do Inc(K);
  while (K < Length(C)) and (CharKind(C[K].Ch) = 0) do Inc(K);
  SetCaretOnly(CRtPos(FCaret.Para, K), AExtend);
end;

procedure TCRichText.MovePage(ALines: Integer; AExtend: Boolean);
var
  K, T: Integer;
  X, Y, H: Double;
begin
  Layout;
  if Length(FLines) = 0 then Exit;
  K := LineIndexOf(FCaret);
  if K < 0 then Exit;
  if not FHasGoal then
  begin
    if PosToPoint(FCaret, X, Y, H) then FGoalX := X;
    FHasGoal := True;
  end;
  T := EnsureRange(K + ALines, 0, High(FLines));
  if T = K then
  begin
    { 先頭の行で上なら文書の頭へ、末尾の行で下なら文書の終わりへ }
    if ALines < 0 then SetCaretOnly(CRtPos(0, 0), AExtend) else SetCaretOnly(CRtPos(High(FParas), ParaLength(High(FParas))), AExtend);
    Exit;
  end;
  FCaret := ClampPos(PointToPos(FGoalX, FLines[T].Top + 1));
  if not AExtend then FAnchor := FCaret;
  FHasPending := False;
  FTyping := False;
  SelChanged;
end;

procedure TCRichText.MoveUp(AExtend: Boolean);
begin
  MovePage(-1, AExtend);
end;

procedure TCRichText.MoveDown(AExtend: Boolean);
begin
  MovePage(1, AExtend);
end;

{ ---- 書式 ---- }

procedure TCRichText.ApplyFormat(const APatch: TCRtFormat);
var
  A, B: TCRtPos;
  I, K, From, To_: Integer;
  C: TCells;
begin
  if not HasSel then
  begin
    if FHasPending then FPending := CRtMerge(FPending, APatch) else FPending := APatch;
    FHasPending := True;
    SelChanged;
    Exit;
  end;
  Snap(False);
  A := GetSelStart;
  B := GetSelEnd;
  for I := A.Para to B.Para do
  begin
    C := CellsOf(FParas[I]);
    if I = A.Para then From := A.Ofs else From := 0;
    if I = B.Para then To_ := B.Ofs else To_ := Length(C);
    for K := From to To_ - 1 do C[K].Fmt := CRtMerge(C[K].Fmt, APatch);
    FParas[I].Runs := RunsOf(C);
  end;
  Changed;
  SelChanged;
end;

procedure TCRichText.SetAlign(AAlign: TCRtAlign);
var
  A, B: TCRtPos;
  I: Integer;
begin
  A := GetSelStart;
  B := GetSelEnd;
  Snap(False);
  for I := A.Para to B.Para do FParas[I].Align := AAlign;
  Changed;
  SelChanged;
end;

function TCRichText.AlignState: TCRtAlign;
begin
  Result := FParas[GetSelStart.Para].Align;
end;

function TCRichText.FormatState(out AMixed: TCRtItems): TCRtFormat;
var
  A, B: TCRtPos;
  I, K, From, To_: Integer;
  C: TCells;
  First: Boolean;
  F, R0: TCRtFormat;
begin
  AMixed := [];
  if not HasSel then Exit(Resolved(TypingFmt));
  A := GetSelStart;
  B := GetSelEnd;
  First := True;
  R0 := CRtNoFormat;
  for I := A.Para to B.Para do
  begin
    C := CellsOf(FParas[I]);
    if I = A.Para then From := A.Ofs else From := 0;
    if I = B.Para then To_ := B.Ofs else To_ := Length(C);
    for K := From to To_ - 1 do
    begin
      F := Resolved(C[K].Fmt);
      if First then begin R0 := F; First := False; end
      else AMixed := AMixed + CRtItemsDiffer(R0, F);
    end;
  end;
  if First then Exit(Resolved(TypingFmt));
  Result := R0;
end;

{ ---- 日本語の入力 ---- }

procedure TCRichText.SetComposition(const S: string; ACursor: Integer);
begin
  if (S = '') and not FComposing then Exit;
  if not FComposing and HasSel then DeleteSel;
  FComposing := S <> '';
  FComp := S;
  FCompCur := EnsureRange(ACursor, 0, UTF8Length(S));
  FLayoutOK := False;
  FHasGoal := False;
  SelChanged;
end;

procedure TCRichText.CommitComposition(const S: string);
begin
  FComposing := False;
  FComp := '';
  FLayoutOK := False;
  if S <> '' then InsertText(S, False) else SelChanged;
end;

procedure TCRichText.CancelComposition;
begin
  if not FComposing then Exit;
  FComposing := False;
  FComp := '';
  FLayoutOK := False;
  SelChanged;
end;

{ ---- 割り付け ---- }

{ 文書の位置の文字番号 → 組み中の文字を含めた「見える」番号 }
function TCRichText.ViewOfs(const P: TCRtPos): Integer;
begin
  Result := P.Ofs;
  if FComposing and (P.Para = FCaret.Para) then
  begin
    if (P.Ofs = FCaret.Ofs) and (CRtComparePos(P, FCaret) = 0) then Inc(Result, FCompCur)
    else if P.Ofs >= FCaret.Ofs then Inc(Result, UTF8Length(FComp));
  end;
end;

function TCRichText.DocOfs(APara, AView: Integer): Integer;
var
  L: Integer;
begin
  Result := AView;
  if FComposing and (APara = FCaret.Para) then
  begin
    L := UTF8Length(FComp);
    if AView > FCaret.Ofs + L then Result := AView - L
    else if AView > FCaret.Ofs then Result := FCaret.Ofs;
  end;
end;

procedure TCRichText.Layout;
type
  TV = record
    Ch: string;
    Fmt: TCRtFormat;
    W, Asc, Desc: Double;
    Comp: Boolean;
  end;
  TToken = record
    S, E, FitE: Integer;
    Latin: Boolean;
  end;
var
  Y, Cur, FitW, FullW: Double;
  I, K, J, N, LS, TS, NT: Integer;
  Cells: TCells;
  V: array of TV;
  Toks: array of TToken;
  Comp: TStringArray;
  EF: TCRtFormat;
  HasComp: Boolean;

  procedure SetV(AIdx: Integer; const ACh: string; const AFmt: TCRtFormat; AComp: Boolean);
  var
    R: TCRtFormat;
  begin
    R := Resolved(AFmt);
    if R.Script <> rsNormal then R.Size := R.Size * ScriptScale;
    V[AIdx].Ch := ACh;
    V[AIdx].Fmt := R;
    V[AIdx].Comp := AComp;
    V[AIdx].W := FMeasurer.CharWidth(ACh, R);
    V[AIdx].Asc := FMeasurer.Ascent(R);
    V[AIdx].Desc := FMeasurer.Descent(R);
  end;

  procedure EmitLine(AFrom, ATo: Integer);
  var
    L: TCRtLine;
    Q, F0, Nn: Integer;
    Xc, A0, D0, Wa: Double;
    Fr: TCRtFrag;
    Metr: TCRtFormat;
  begin
    L := Default(TCRtLine);
    L.Para := I;
    L.StartOfs := AFrom;
    L.EndOfs := ATo;
    A0 := 0;
    D0 := 0;
    SetLength(L.CellX, ATo - AFrom + 1);
    Xc := 0;
    for Q := AFrom to ATo - 1 do
    begin
      L.CellX[Q - AFrom] := Xc;
      Xc := Xc + V[Q].W;
      A0 := Max(A0, V[Q].Asc);
      D0 := Max(D0, V[Q].Desc);
    end;
    L.CellX[ATo - AFrom] := Xc;
    { 行末の空白は、配置の幅に数えない }
    Q := ATo;
    while (Q > AFrom) and (CharKind(V[Q - 1].Ch) = 0) do Dec(Q);
    Wa := L.CellX[Q - AFrom];
    if ATo = AFrom then
    begin
      Metr := Resolved(FParas[I].EndFmt);
      A0 := FMeasurer.Ascent(Metr);
      D0 := FMeasurer.Descent(Metr);
    end;
    L.Top := Y;
    L.Baseline := Y + A0;
    L.Height := A0 + D0;
    L.Width := Xc;
    L.X0 := 0;
    if FWrap and (FWidth > 0) and (Wa < FWidth) then
      case FParas[I].Align of
        raCenter: L.X0 := (FWidth - Wa) / 2;
        raRight: L.X0 := FWidth - Wa;
      end;
    for Q := 0 to High(L.CellX) do L.CellX[Q] := L.CellX[Q] + L.X0;
    { 断片：書式（と組み中か）が同じ連続したセル }
    F0 := AFrom;
    for Q := AFrom to ATo do
      if (Q = ATo) or ((Q > F0) and (not CRtSameFormat(V[Q].Fmt, V[F0].Fmt) or (V[Q].Comp <> V[F0].Comp))) then
      begin
        if Q > F0 then
        begin
          Fr := Default(TCRtFrag);
          for Nn := F0 to Q - 1 do Fr.Text := Fr.Text + V[Nn].Ch;
          Fr.Fmt := V[F0].Fmt;
          Fr.Comp := V[F0].Comp;
          Fr.StartOfs := F0;
          Fr.EndOfs := Q;
          Fr.X := L.CellX[F0 - AFrom];
          Fr.W := L.CellX[Q - AFrom] - L.CellX[F0 - AFrom];
          SetLength(L.Frags, Length(L.Frags) + 1);
          L.Frags[High(L.Frags)] := Fr;
        end;
        F0 := Q;
      end;
    SetLength(FLines, Length(FLines) + 1);
    FLines[High(FLines)] := L;
    Y := Y + L.Height;
  end;

begin
  if FLayoutOK then Exit;
  FLines := nil;
  FTotalH := 0;
  FLayoutOK := True;
  if FMeasurer = nil then Exit;
  Y := 0;
  EF := TypingFmt;
  for I := 0 to High(FParas) do
  begin
    Cells := CellsOf(FParas[I]);
    Comp := nil;
    HasComp := FComposing and (I = FCaret.Para);
    if HasComp then Comp := SplitCp(FComp);
    SetLength(V, Length(Cells) + Length(Comp));
    K := 0;
    for J := 0 to Length(Cells) do
    begin
      if HasComp and (J = FCaret.Ofs) then
        for LS := 0 to High(Comp) do begin SetV(K, Comp[LS], EF, True); Inc(K); end;
      if J < Length(Cells) then begin SetV(K, Cells[J].Ch, Cells[J].Fmt, False); Inc(K); end;
    end;
    N := K;
    { 折り返しの区切り（トークン）に分ける。行頭に置けない文字は直前に付け、行末に置けない文字は次の文字を付け、後ろの空白はぶら下げる }
    Toks := nil;
    K := 0;
    while K < N do
    begin
      TS := K;
      if CharKind(V[K].Ch) = 0 then Inc(K)
      else if IsWide(Cp(V[K].Ch)) then Inc(K)
      else
      begin
        Inc(K);
        while (K < N) and (CharKind(V[K].Ch) <> 0) and not IsWide(Cp(V[K].Ch)) and not InSet(HeadProhibited, V[K].Ch) do Inc(K);
      end;
      while (K < N) and InSet(HeadProhibited, V[K].Ch) and (CharKind(V[K].Ch) <> 0) do Inc(K);
      while (K < N) and InSet(TailProhibited, V[K - 1].Ch) and (CharKind(V[K].Ch) <> 0) do
      begin
        Inc(K);
        while (K < N) and InSet(HeadProhibited, V[K].Ch) and (CharKind(V[K].Ch) <> 0) do Inc(K);
      end;
      NT := K;
      while (K < N) and (CharKind(V[K].Ch) = 0) do Inc(K);
      SetLength(Toks, Length(Toks) + 1);
      Toks[High(Toks)].S := TS;
      Toks[High(Toks)].E := K;
      Toks[High(Toks)].FitE := NT;
      Toks[High(Toks)].Latin := not IsWide(Cp(V[TS].Ch)) and (CharKind(V[TS].Ch) <> 0);
    end;
    { 詰める }
    LS := 0;
    Cur := 0;
    for J := 0 to High(Toks) do
    begin
      FitW := 0;
      for K := Toks[J].S to Toks[J].FitE - 1 do FitW := FitW + V[K].W;
      FullW := FitW;
      for K := Toks[J].FitE to Toks[J].E - 1 do FullW := FullW + V[K].W;
      if FWrap and (FWidth > 0) and (Cur > 0) and (Cur + FitW > FWidth + 0.0001) then
      begin
        EmitLine(LS, Toks[J].S);
        LS := Toks[J].S;
        Cur := 0;
      end;
      if FWrap and (FWidth > 0) and (FitW > FWidth + 0.0001) and Toks[J].Latin then
      begin
        { 1 語が幅より長いときだけ、語の途中で折り返す }
        for K := Toks[J].S to Toks[J].FitE - 1 do
        begin
          if (Cur > 0) and (Cur + V[K].W > FWidth + 0.0001) then
          begin
            EmitLine(LS, K);
            LS := K;
            Cur := 0;
          end;
          Cur := Cur + V[K].W;
        end;
        for K := Toks[J].FitE to Toks[J].E - 1 do Cur := Cur + V[K].W;
      end
      else Cur := Cur + FullW;
    end;
    EmitLine(LS, N);
  end;
  FTotalH := Y;
end;

function TCRichText.LineCount: Integer;
begin
  Layout;
  Result := Length(FLines);
end;

function TCRichText.Line(AIndex: Integer): TCRtLine;
begin
  Layout;
  Result := FLines[AIndex];
end;

function TCRichText.TotalHeight: Double;
begin
  Layout;
  Result := FTotalH;
end;

function TCRichText.PosToPoint(const P: TCRtPos; out X, Y, H: Double): Boolean;
var
  K, V: Integer;
begin
  Result := False;
  X := 0; Y := 0; H := 0;
  Layout;
  K := LineIndexOf(ClampPos(P));
  if K < 0 then Exit;
  V := EnsureRange(ViewOfs(ClampPos(P)), FLines[K].StartOfs, FLines[K].EndOfs);
  X := FLines[K].CellX[V - FLines[K].StartOfs];
  Y := FLines[K].Top;
  H := FLines[K].Height;
  Result := True;
end;

function TCRichText.PointToPos(X, Y: Double): TCRtPos;
var
  K, J, V: Integer;
begin
  Layout;
  if Length(FLines) = 0 then Exit(CRtPos(0, 0));
  K := 0;
  for J := 0 to High(FLines) do
    if FLines[J].Top <= Y then K := J;
  V := FLines[K].EndOfs;
  for J := FLines[K].StartOfs to FLines[K].EndOfs - 1 do
    if X < (FLines[K].CellX[J - FLines[K].StartOfs] + FLines[K].CellX[J - FLines[K].StartOfs + 1]) / 2 then
    begin
      V := J;
      Break;
    end;
  { 折り返した行の終わり（次の行の頭と同じ位置）には、置かない }
  if (V = FLines[K].EndOfs) and (K < High(FLines)) and (FLines[K + 1].Para = FLines[K].Para) and (V > FLines[K].StartOfs) then Dec(V);
  Result := CRtPos(FLines[K].Para, DocOfs(FLines[K].Para, V));
end;

end.
