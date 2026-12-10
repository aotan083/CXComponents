{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCRichEdit ― 書式付きの文字の編集欄（TCRichEdit）。
  中身（uCRichText.TCRichText）を 1 つ持ち、TCanvas で測る・描く。キーと日本語の入力は、見えない入力欄で受ける。
  設計書：docs\TCRichEdit_Design.md 5.2・6 章 }
unit uCRichEdit;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Types, Controls, Graphics, StdCtrls, ExtCtrls, Forms, Clipbrd, LCLType, LCLIntf, LazUTF8,
  {$IFDEF MSWINDOWS}Windows, Messages, Imm,{$ENDIF}
  uCRichText;

type
  TCRichEdit = class;

  { 見えない入力欄（キーと日本語の入力の受け皿） }
  TCRichInput = class(TEdit)
  public
    Owner2: TCRichEdit;
    {$IFDEF MSWINDOWS}
    procedure WndProc(var Msg: TMessage); override;
    {$ENDIF}
  end;

  TCRichEdit = class(TCustomControl)
  private
    FRt: TCRichText;
    FMeas: TCRtMeasurer;
    FInp: TCRichInput;
    FScroll: TScrollBar;
    FTimer: TTimer;
    FCaretOn: Boolean;
    FTop: Integer;                       // 縦のスクロール（ピクセル）
    FMargin: Integer;
    FReadOnly, FWordWrap, FShowScroll: Boolean;
    FDragging: Boolean;
    FUpdating: Boolean;
    FOnChange, FOnSelChange: TNotifyEvent;
    procedure SetMargin(AValue: Integer);
    procedure SetReadOnly(AValue: Boolean);
    procedure SetWordWrap(AValue: Boolean);
    procedure SetShowScroll(AValue: Boolean);
    function GetJson: string;
    procedure SetJson(const AValue: string);
    function GetPlain: string;
    procedure SetPlain(const AValue: string);
    procedure SyncDefault;
    procedure Relayout;
    procedure RtChange(Sender: TObject);
    procedure RtSel(Sender: TObject);
    procedure ScrollChange(Sender: TObject);
    procedure TimerTick(Sender: TObject);
    procedure InpChange(Sender: TObject);
    procedure InpKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure InpEnter(Sender: TObject);
    procedure InpExit(Sender: TObject);
    function ToDoc(X, Y: Integer): TCRtPos;
    procedure EnsureCaretVisible;
    procedure PlaceImeWindows;
    procedure ToggleFmt(AItem: TCRtItem);
  protected
    procedure Paint; override;
    procedure Resize; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure MouseMove(Shift: TShiftState; X, Y: Integer); override;
    procedure MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    function DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean; override;
    procedure FontChanged(Sender: TObject); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetFocusEdit;
    { 見えない入力欄が受けたキー（試験からも呼ぶ）。扱ったら Key を 0 にする }
    procedure HandleKey(var Key: Word; Shift: TShiftState);
    { 見えない入力欄が受けた文字・日本語の入力（試験からも呼ぶ） }
    procedure InputText(const S: string);
    procedure ImeStart;
    procedure ImeComposition(const S: string; ACursor: Integer);
    procedure ImeResult(const S: string);
    procedure ImeEnd;
    procedure ApplyFormat(const AFmt: TCRtFormat);
    procedure SetAlign(AAlign: TCRtAlign);
    function FormatState(out AMixed: TCRtItems): TCRtFormat;
    procedure Undo;
    procedure Redo;
    procedure CutToClipboard;
    procedure CopyToClipboard;
    procedure PasteFromClipboard;
    procedure SelectAll;
    property Content: TCRichText read FRt;
    property ScrollTop: Integer read FTop;
  published
    property Json: string read GetJson write SetJson stored False;
    property PlainText: string read GetPlain write SetPlain stored False;
    property ReadOnly: Boolean read FReadOnly write SetReadOnly default False;
    property WordWrap: Boolean read FWordWrap write SetWordWrap default True;
    property ShowScrollBar: Boolean read FShowScroll write SetShowScroll default True;
    property Margin: Integer read FMargin write SetMargin default 4;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    property OnSelChange: TNotifyEvent read FOnSelChange write FOnSelChange;
    property Align;
    property Anchors;
    property BorderSpacing;
    property Color default clWindow;
    property Enabled;
    property Font;
    property PopupMenu;
    property ParentColor;
    property ParentFont;
    property Visible;
    property OnEnter;
    property OnExit;
  end;

implementation

var
  GFmtId: TClipboardFormat = 0;

function RichFormat: TClipboardFormat;
begin
  if GFmtId = 0 then GFmtId := RegisterClipboardFormat('application/x-cxrichtext');
  Result := GFmtId;
end;

type
  { Canvas で測る }
  TCanvasMeasurer = class(TCRtMeasurer)
  private
    FCanvas: TCanvas;
    FKey: string;
    FAsc, FDesc: Double;
  public
    constructor Create(ACanvas: TCanvas);
    procedure Select(const F: TCRtFormat);
    function CharWidth(const ACh: string; const F: TCRtFormat): Double; override;
    function Ascent(const F: TCRtFormat): Double; override;
    function Descent(const F: TCRtFormat): Double; override;
  end;

constructor TCanvasMeasurer.Create(ACanvas: TCanvas);
begin
  inherited Create;
  FCanvas := ACanvas;
end;

procedure TCanvasMeasurer.Select(const F: TCRtFormat);
var
  K: string;
  St: TFontStyles;
  TM: TTextMetric;
begin
  K := Format('%s|%g|%d|%d|%d|%d', [F.Name, F.Size, Ord(F.Bold), Ord(F.Italic), Ord(F.Underline), Ord(F.Strike)]);
  if (K = FKey) and (FCanvas.Font.Color = ColorToRGB(F.Color)) then Exit;
  St := [];
  if F.Bold = rtOn then Include(St, fsBold);
  if F.Italic = rtOn then Include(St, fsItalic);
  if F.Underline in [ruSingle, ruDouble] then Include(St, fsUnderline);
  if F.Strike = rtOn then Include(St, fsStrikeOut);
  FCanvas.Font.Name := F.Name;
  FCanvas.Font.Height := -Max(1, Round(F.Size * FCanvas.Font.PixelsPerInch / 72));
  FCanvas.Font.Style := St;
  FCanvas.Font.Color := ColorToRGB(F.Color);
  if K <> FKey then
  begin
    FKey := K;
    FillChar(TM, SizeOf(TM), 0);
    GetTextMetrics(FCanvas.Handle, TM);
    FAsc := TM.tmAscent;
    FDesc := TM.tmDescent;
    if FAsc + FDesc <= 0 then begin FAsc := FCanvas.TextHeight('Ag') * 0.8; FDesc := FCanvas.TextHeight('Ag') * 0.2; end;
  end;
end;

function TCanvasMeasurer.CharWidth(const ACh: string; const F: TCRtFormat): Double;
begin
  Select(F);
  Result := FCanvas.TextWidth(ACh);
end;

function TCanvasMeasurer.Ascent(const F: TCRtFormat): Double;
begin
  Select(F);
  Result := FAsc;
end;

function TCanvasMeasurer.Descent(const F: TCRtFormat): Double;
begin
  Select(F);
  Result := FDesc;
end;

{ ---------- 入力欄 ---------- }

{$IFDEF MSWINDOWS}
procedure TCRichInput.WndProc(var Msg: TMessage);
var
  H: HIMC;
  L: LongInt;
  W: UnicodeString;
  Cur: Integer;
begin
  if Owner2 <> nil then
    case Msg.Msg of
      WM_IME_STARTCOMPOSITION:
        begin
          Owner2.ImeStart;
          Msg.Result := 0;
          Exit;
        end;
      WM_IME_COMPOSITION:
        begin
          H := ImmGetContext(Handle);
          if H <> 0 then
            try
              if (Msg.LParam and GCS_RESULTSTR) <> 0 then
              begin
                L := ImmGetCompositionStringW(H, GCS_RESULTSTR, nil, 0);
                SetLength(W, Max(0, L) div 2);
                if L > 0 then ImmGetCompositionStringW(H, GCS_RESULTSTR, PWideChar(W), L);
                Owner2.ImeResult(UTF16ToUTF8(W));
              end;
              if (Msg.LParam and GCS_COMPSTR) <> 0 then
              begin
                L := ImmGetCompositionStringW(H, GCS_COMPSTR, nil, 0);
                SetLength(W, Max(0, L) div 2);
                if L > 0 then ImmGetCompositionStringW(H, GCS_COMPSTR, PWideChar(W), L);
                Cur := ImmGetCompositionStringW(H, GCS_CURSORPOS, nil, 0);
                if Cur < 0 then Cur := Length(W);
                Owner2.ImeComposition(UTF16ToUTF8(W), UTF8Length(UTF16ToUTF8(Copy(W, 1, Cur))));
              end;
            finally
              ImmReleaseContext(Handle, H);
            end;
          Msg.Result := 0;
          Exit;
        end;
      WM_IME_ENDCOMPOSITION:
        begin
          Owner2.ImeEnd;
          Msg.Result := 0;
          Exit;
        end;
    end;
  inherited WndProc(Msg);
end;
{$ENDIF}

{ ---------- TCRichEdit ---------- }

constructor TCRichEdit.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque, csDoubleClicks, csTripleClicks];
  Width := 240;
  Height := 120;
  Color := clWindow;
  Font.Color := clWindowText;
  Cursor := crIBeam;
  FMargin := 4;
  FWordWrap := True;
  FShowScroll := True;
  FRt := TCRichText.Create;
  FMeas := TCanvasMeasurer.Create(Canvas);
  FRt.Measurer := FMeas;
  FRt.OnChange := @RtChange;
  FRt.OnSelChange := @RtSel;
  FInp := TCRichInput.Create(Self);
  FInp.Owner2 := Self;
  FInp.Parent := Self;
  FInp.BorderStyle := bsNone;
  FInp.SetBounds(0, 0, 1, 1);
  FInp.OnChange := @InpChange;
  FInp.OnKeyDown := @InpKeyDown;
  FInp.OnEnter := @InpEnter;
  FInp.OnExit := @InpExit;
  FScroll := TScrollBar.Create(Self);
  FScroll.Kind := sbVertical;
  FScroll.Parent := Self;
  FScroll.Align := alRight;
  FScroll.TabStop := False;
  FScroll.Visible := False;
  FScroll.OnChange := @ScrollChange;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 530;
  FTimer.Enabled := False;
  FTimer.OnTimer := @TimerTick;
  SyncDefault;
end;

destructor TCRichEdit.Destroy;
begin
  FRt.Free;
  FMeas.Free;
  inherited Destroy;
end;

procedure TCRichEdit.SyncDefault;
var
  D: TCRtFormat;
begin
  D := FRt.DefaultFormat;
  D.Name := Font.Name;
  if (D.Name = '') or (D.Name = 'default') then D.Name := 'sans-serif';
  D.Size := Abs(Font.Size);
  if D.Size <= 0 then D.Size := 10;
  D.HasColor := True;
  D.Color := Font.Color;
  FRt.DefaultFormat := D;
end;

procedure TCRichEdit.FontChanged(Sender: TObject);
begin
  inherited FontChanged(Sender);
  if FRt <> nil then SyncDefault;
end;

procedure TCRichEdit.SetMargin(AValue: Integer);
begin
  if FMargin = AValue then Exit;
  FMargin := Max(0, AValue);
  Relayout;
end;

procedure TCRichEdit.SetReadOnly(AValue: Boolean);
begin
  FReadOnly := AValue;
end;

procedure TCRichEdit.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap = AValue then Exit;
  FWordWrap := AValue;
  FRt.Wrap := AValue;
  Relayout;
end;

procedure TCRichEdit.SetShowScroll(AValue: Boolean);
begin
  if FShowScroll = AValue then Exit;
  FShowScroll := AValue;
  Relayout;
end;

function TCRichEdit.GetJson: string;
begin
  Result := FRt.Json;
end;

procedure TCRichEdit.SetJson(const AValue: string);
begin
  FRt.Json := AValue;
  FRt.ClearUndo;
end;

function TCRichEdit.GetPlain: string;
begin
  Result := FRt.Text;
end;

procedure TCRichEdit.SetPlain(const AValue: string);
begin
  FRt.Text := AValue;
  FRt.ClearUndo;
end;

{ 幅・スクロールバー・スクロール位置を整える }
procedure TCRichEdit.Relayout;
var
  W, VH: Integer;
  Need: Boolean;
begin
  if FUpdating or (FRt = nil) or not HandleAllocated then Exit;
  FUpdating := True;
  try
    W := ClientWidth - 2 * FMargin;
    Need := False;
    if FShowScroll then
    begin
      FRt.LayoutWidth := Max(10, W);
      Need := FRt.TotalHeight + 2 * FMargin > ClientHeight;
      if Need and not FScroll.Visible then FScroll.Visible := True
      else if (not Need) and FScroll.Visible then FScroll.Visible := False;
      if Need then W := ClientWidth - 2 * FMargin;
    end
    else if FScroll.Visible then FScroll.Visible := False;
    if FScroll.Visible then W := Max(10, ClientWidth - FScroll.Width - 2 * FMargin);
    FRt.LayoutWidth := Max(10, W);
    VH := Ceil(FRt.TotalHeight) + 2 * FMargin;
    FTop := EnsureRange(FTop, 0, Max(0, VH - ClientHeight));
    if FScroll.Visible then
    begin
      FScroll.SetParams(FTop, 0, VH, Max(1, ClientHeight));
      FScroll.LargeChange := Max(1, ClientHeight - 20);
      FScroll.SmallChange := 20;
    end;
  finally
    FUpdating := False;
  end;
  Invalidate;
end;

procedure TCRichEdit.Resize;
begin
  inherited Resize;
  Relayout;
end;

procedure TCRichEdit.ScrollChange(Sender: TObject);
begin
  if FUpdating then Exit;
  FTop := FScroll.Position;
  Invalidate;
end;

procedure TCRichEdit.EnsureCaretVisible;
var
  X, Y, H: Double;
  VH: Integer;
begin
  if not FRt.PosToPoint(FRt.Caret, X, Y, H) then Exit;
  VH := Ceil(FRt.TotalHeight) + 2 * FMargin;
  if Y + FMargin < FTop then FTop := Round(Y)
  else if Y + H + FMargin > FTop + ClientHeight then FTop := Round(Y + H) + 2 * FMargin - ClientHeight;
  FTop := EnsureRange(FTop, 0, Max(0, VH - ClientHeight));
  if FScroll.Visible and (FScroll.Position <> FTop) then
  begin
    FUpdating := True;
    try FScroll.Position := FTop; finally FUpdating := False; end;
  end;
end;

procedure TCRichEdit.RtChange(Sender: TObject);
begin
  Relayout;
  if Assigned(FOnChange) then FOnChange(Self);
end;

procedure TCRichEdit.RtSel(Sender: TObject);
begin
  FCaretOn := True;
  if not HandleAllocated then begin if Assigned(FOnSelChange) then FOnSelChange(Self); Exit; end;
  Relayout;
  EnsureCaretVisible;
  PlaceImeWindows;
  Invalidate;
  if Assigned(FOnSelChange) then FOnSelChange(Self);
end;

procedure TCRichEdit.TimerTick(Sender: TObject);
begin
  FCaretOn := not FCaretOn;
  Invalidate;
end;

procedure TCRichEdit.InpEnter(Sender: TObject);
begin
  FCaretOn := True;
  FTimer.Enabled := True;
  Invalidate;
end;

procedure TCRichEdit.InpExit(Sender: TObject);
begin
  FTimer.Enabled := False;
  FCaretOn := False;
  Invalidate;
end;

procedure TCRichEdit.SetFocusEdit;
begin
  if FInp.CanFocus then FInp.SetFocus;
end;

{ ---- 描く ---- }

procedure TCRichEdit.Paint;
var
  M: TCanvasMeasurer;
  I, K, A, B, S0, S1: Integer;
  L: TCRtLine;
  Fr: TCRtFrag;
  SA, SB: TCRtPos;
  X0, X1, Y, Asc, Sh, X, YC, HC: Double;
  Sel, LastOfPara: Boolean;
  R: TRect;
begin
  M := TCanvasMeasurer(FMeas);
  Canvas.Brush.Style := bsSolid;
  Canvas.Brush.Color := Color;
  Canvas.FillRect(ClientRect);
  Sel := FRt.HasSel and not FRt.Composing;
  SA := FRt.SelStart;
  SB := FRt.SelEnd;
  for I := 0 to FRt.LineCount - 1 do
  begin
    L := FRt.Line(I);
    if (L.Top + L.Height + FMargin < FTop) or (L.Top + FMargin > FTop + ClientHeight) then Continue;
    Y := L.Top + FMargin - FTop;
    { 選びの背景 }
    if Sel and (L.Para >= SA.Para) and (L.Para <= SB.Para) then
    begin
      S0 := L.StartOfs;
      S1 := L.EndOfs;
      if L.Para = SA.Para then S0 := Max(S0, SA.Ofs);
      if L.Para = SB.Para then S1 := Min(S1, SB.Ofs);
      LastOfPara := (I = FRt.LineCount - 1) or (FRt.Line(I + 1).Para <> L.Para);
      if (S1 > S0) or (LastOfPara and (L.Para < SB.Para) and (S0 <= S1)) then
      begin
        X0 := L.CellX[Max(S0, L.StartOfs) - L.StartOfs];
        X1 := L.CellX[Min(S1, L.EndOfs) - L.StartOfs];
        if (L.Para < SB.Para) and (S1 = L.EndOfs) and LastOfPara then X1 := X1 + 6;
        if X1 > X0 then
        begin
          Canvas.Brush.Color := clHighlight;
          Canvas.FillRect(Round(X0) + FMargin, Round(Y), Round(X1) + FMargin, Round(Y + L.Height));
        end;
      end;
    end;
    { 文字 }
    Canvas.Brush.Style := bsClear;
    for K := 0 to High(L.Frags) do
    begin
      Fr := L.Frags[K];
      M.Select(Fr.Fmt);
      Asc := M.Ascent(Fr.Fmt);
      Sh := 0;
      case Fr.Fmt.Script of
        rsSuper: Sh := -Fr.Fmt.Size * 0.6;
        rsSub: Sh := Fr.Fmt.Size * 0.25;
      end;
      Canvas.Font.Color := ColorToRGB(Fr.Fmt.Color);
      if Sel and (L.Para >= SA.Para) and (L.Para <= SB.Para) then
      begin
        { 選びの中の文字は、選びの文字の色 }
        A := Max(Fr.StartOfs, IfThen((L.Para = SA.Para), SA.Ofs, 0));
        B := Min(Fr.EndOfs, IfThen((L.Para = SB.Para), SB.Ofs, MaxInt));
        if (A <= Fr.StartOfs) and (B >= Fr.EndOfs) then Canvas.Font.Color := clHighlightText;
      end;
      if Fr.Comp then
      begin
        Canvas.Font.Style := Canvas.Font.Style + [fsUnderline];
      end;
      Canvas.TextOut(Round(L.CellX[Fr.StartOfs - L.StartOfs]) + FMargin, Round(Y + L.Baseline - L.Top - Asc + Sh), Fr.Text);
      if Fr.Comp then Canvas.Font.Style := Canvas.Font.Style - [fsUnderline];
    end;
    Canvas.Brush.Style := bsSolid;
  end;
  { カーソル }
  if FCaretOn and FInp.Focused and not FRt.HasSel and FRt.PosToPoint(FRt.Caret, X, YC, HC) then
  begin
    Canvas.Pen.Color := ColorToRGB(FRt.DefaultFormat.Color);
    Canvas.Pen.Width := 1;
    R.Left := Round(X) + FMargin;
    R.Top := Round(YC) + FMargin - FTop;
    R.Bottom := Round(YC + HC) + FMargin - FTop;
    Canvas.Line(R.Left, R.Top, R.Left, R.Bottom);
  end;
end;

{ ---- マウス ---- }

function TCRichEdit.ToDoc(X, Y: Integer): TCRtPos;
begin
  Result := FRt.PointToPos(X - FMargin, Y + FTop - FMargin);
end;

procedure TCRichEdit.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  P: TCRtPos;
begin
  inherited MouseDown(Button, Shift, X, Y);
  SetFocusEdit;
  if Button <> mbLeft then Exit;
  if FRt.Composing then Exit;
  P := ToDoc(X, Y);
  if ssTriple in Shift then FRt.SelectParaAt(P)
  else if ssDouble in Shift then FRt.SelectWordAt(P)
  else if ssShift in Shift then FRt.SetSel(FRt.Anchor, P)
  else begin FRt.SetSel(P, P); FDragging := True; end;
end;

procedure TCRichEdit.MouseMove(Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseMove(Shift, X, Y);
  if FDragging and (ssLeft in Shift) then FRt.SetSel(FRt.Anchor, ToDoc(X, Y));
end;

procedure TCRichEdit.MouseUp(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  inherited MouseUp(Button, Shift, X, Y);
  FDragging := False;
end;

function TCRichEdit.DoMouseWheel(Shift: TShiftState; WheelDelta: Integer; MousePos: TPoint): Boolean;
var
  VH: Integer;
begin
  Result := True;
  VH := Ceil(FRt.TotalHeight) + 2 * FMargin;
  FTop := EnsureRange(FTop - WheelDelta div 120 * 48, 0, Max(0, VH - ClientHeight));
  if FScroll.Visible then
  begin
    FUpdating := True;
    try FScroll.Position := FTop; finally FUpdating := False; end;
  end;
  Invalidate;
end;

{ ---- キー ---- }

procedure TCRichEdit.ToggleFmt(AItem: TCRtItem);
var
  F: TCRtFormat;
  Mx: TCRtItems;
  P: TCRtFormat;
begin
  F := FRt.FormatState(Mx);
  P := CRtNoFormat;
  case AItem of
    riBold: if (F.Bold = rtOn) and not (riBold in Mx) then P.Bold := rtOff else P.Bold := rtOn;
    riItalic: if (F.Italic = rtOn) and not (riItalic in Mx) then P.Italic := rtOff else P.Italic := rtOn;
    riUnderline: if (F.Underline = ruSingle) and not (riUnderline in Mx) then P.Underline := ruNone else P.Underline := ruSingle;
  else
    Exit;
  end;
  ApplyFormat(P);
end;

procedure TCRichEdit.HandleKey(var Key: Word; Shift: TShiftState);
var
  Ctrl, Sh: Boolean;
begin
  if FRt.Composing then Exit;
  Ctrl := ssCtrl in Shift;
  Sh := ssShift in Shift;
  case Key of
    VK_LEFT: if Ctrl then FRt.MoveWordLeft(Sh) else FRt.MoveLeft(Sh);
    VK_RIGHT: if Ctrl then FRt.MoveWordRight(Sh) else FRt.MoveRight(Sh);
    VK_UP: FRt.MoveUp(Sh);
    VK_DOWN: FRt.MoveDown(Sh);
    VK_HOME: if Ctrl then FRt.MoveDocHome(Sh) else FRt.MoveHome(Sh);
    VK_END: if Ctrl then FRt.MoveDocEnd(Sh) else FRt.MoveEnd(Sh);
    VK_PRIOR: FRt.MovePage(-Max(1, ClientHeight div 16), Sh);
    VK_NEXT: FRt.MovePage(Max(1, ClientHeight div 16), Sh);
    VK_BACK: if not FReadOnly then begin if Ctrl then FRt.DeleteWordLeft else FRt.Backspace; end;
    VK_DELETE:
      if Sh and not Ctrl then CutToClipboard
      else if not FReadOnly then begin if Ctrl then FRt.DeleteWordRight else FRt.DeleteForward; end;
    VK_RETURN: if not FReadOnly then FRt.InsertText(#10);
    VK_INSERT:
      if Ctrl then CopyToClipboard else if Sh then PasteFromClipboard;
    Ord('A'): if Ctrl then SelectAll else Exit;
    Ord('C'): if Ctrl then CopyToClipboard else Exit;
    Ord('X'): if Ctrl then CutToClipboard else Exit;
    Ord('V'): if Ctrl then PasteFromClipboard else Exit;
    Ord('Z'): if Ctrl then Undo else Exit;
    Ord('Y'): if Ctrl then Redo else Exit;
    Ord('B'): if Ctrl then ToggleFmt(riBold) else Exit;
    Ord('I'): if Ctrl then ToggleFmt(riItalic) else Exit;
    Ord('U'): if Ctrl then ToggleFmt(riUnderline) else Exit;
  else
    Exit;
  end;
  Key := 0;
end;

procedure TCRichEdit.InpKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  HandleKey(Key, Shift);
  { Ctrl 付きの文字キーは、入力欄に文字として入れない }
  if (Key <> 0) and (ssCtrl in Shift) and (Key >= 65) and (Key <= 90) then Key := 0;
end;

procedure TCRichEdit.InpChange(Sender: TObject);
var
  S: string;
begin
  if FInp.Text = '' then Exit;
  S := FInp.Text;
  FInp.Text := '';
  if not FRt.Composing then InputText(S);
end;

procedure TCRichEdit.InputText(const S: string);
begin
  if FReadOnly or (S = '') then Exit;
  if (UTF8Length(S) = 1) then FRt.InsertText(S, True) else FRt.InsertText(S);
end;

{ ---- 日本語の入力 ---- }

procedure TCRichEdit.ImeStart;
begin
  if FReadOnly then Exit;
  PlaceImeWindows;
end;

procedure TCRichEdit.ImeComposition(const S: string; ACursor: Integer);
begin
  if FReadOnly then Exit;
  FRt.SetComposition(S, ACursor);
end;

procedure TCRichEdit.ImeResult(const S: string);
begin
  if FReadOnly then begin FRt.CancelComposition; Exit; end;
  FRt.CommitComposition(S);
end;

procedure TCRichEdit.ImeEnd;
begin
  FRt.CancelComposition;
end;

procedure TCRichEdit.PlaceImeWindows;
{$IFDEF MSWINDOWS}
var
  H: HIMC;
  CF: COMPOSITIONFORM;
  CA: CANDIDATEFORM;
  X, Y, Hh: Double;
begin
  if not FInp.HandleAllocated or not FInp.Focused then Exit;
  if not FRt.PosToPoint(FRt.Caret, X, Y, Hh) then Exit;
  H := ImmGetContext(FInp.Handle);
  if H = 0 then Exit;
  try
    FillChar(CF, SizeOf(CF), 0);
    CF.dwStyle := CFS_POINT;
    CF.ptCurrentPos := Types.Point(Round(X) + FMargin, Round(Y) + FMargin - FTop);
    ImmSetCompositionWindow(H, @CF);
    FillChar(CA, SizeOf(CA), 0);
    CA.dwStyle := CFS_CANDIDATEPOS;
    CA.ptCurrentPos := Types.Point(Round(X) + FMargin, Round(Y + Hh) + FMargin - FTop);
    ImmSetCandidateWindow(H, @CA);
  finally
    ImmReleaseContext(FInp.Handle, H);
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

{ ---- 編集 ---- }

procedure TCRichEdit.ApplyFormat(const AFmt: TCRtFormat);
begin
  if FReadOnly then Exit;
  FRt.ApplyFormat(AFmt);
end;

procedure TCRichEdit.SetAlign(AAlign: TCRtAlign);
begin
  if FReadOnly then Exit;
  FRt.SetAlign(AAlign);
end;

function TCRichEdit.FormatState(out AMixed: TCRtItems): TCRtFormat;
begin
  Result := FRt.FormatState(AMixed);
end;

procedure TCRichEdit.Undo;
begin
  if not FReadOnly then FRt.Undo;
end;

procedure TCRichEdit.Redo;
begin
  if not FReadOnly then FRt.Redo;
end;

procedure TCRichEdit.SelectAll;
begin
  FRt.SelectAll;
end;

procedure TCRichEdit.CopyToClipboard;
var
  MS: TMemoryStream;
  J: string;
begin
  if not FRt.HasSel then Exit;
  J := FRt.SelJson;
  MS := TMemoryStream.Create;
  try
    Clipboard.Open;
    try
      Clipboard.Clear;
      Clipboard.AsText := FRt.SelText;
      if J <> '' then
      begin
        MS.WriteBuffer(J[1], Length(J));
        MS.Position := 0;
        Clipboard.AddFormat(RichFormat, MS);
      end;
    finally
      Clipboard.Close;
    end;
  finally
    MS.Free;
  end;
end;

procedure TCRichEdit.CutToClipboard;
begin
  if FReadOnly then begin CopyToClipboard; Exit; end;
  CopyToClipboard;
  FRt.DeleteSel;
end;

procedure TCRichEdit.PasteFromClipboard;
var
  MS: TMemoryStream;
  J: string;
begin
  if FReadOnly then Exit;
  if Clipboard.HasFormat(RichFormat) then
  begin
    MS := TMemoryStream.Create;
    try
      if Clipboard.GetFormat(RichFormat, MS) and (MS.Size > 0) then
      begin
        SetLength(J, MS.Size);
        MS.Position := 0;
        MS.ReadBuffer(J[1], MS.Size);
        if FRt.CanPasteJson(J) then begin FRt.PasteJson(J); Exit; end;
      end;
    finally
      MS.Free;
    end;
  end;
  J := Clipboard.AsText;
  if J <> '' then FRt.InsertText(J);
end;

end.
