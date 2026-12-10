{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsDataFile の一部（{$I} で取り込む）：xlsx の読み込み：XML を前から順に読む・シートの中身（設計書 18 章）。
  分けたのは、ファイルを小さくして読みやすくするため（2026-12-06）。中身は変えていない。 }

{ =====================  xlsx（設計書 18章）：読み込み  ===================== }

const
  XlIndexed: array[0..63] of Cardinal = (
    $000000, $FFFFFF, $FF0000, $00FF00, $0000FF, $FFFF00, $FF00FF, $00FFFF,
    $000000, $FFFFFF, $FF0000, $00FF00, $0000FF, $FFFF00, $FF00FF, $00FFFF,
    $800000, $008000, $000080, $808000, $800080, $008080, $C0C0C0, $808080,
    $9999FF, $993366, $FFFFCC, $CCFFFF, $660066, $FF8080, $0066CC, $CCCCFF,
    $000080, $FF00FF, $FFFF00, $00FFFF, $800080, $800000, $008080, $0000FF,
    $00CCFF, $CCFFFF, $CCFFCC, $FFFF99, $99CCFF, $FF99CC, $CC99FF, $FFCC99,
    $3366FF, $33CCCC, $99CC00, $FFCC00, $FF9900, $FF6600, $666699, $969696,
    $003366, $339966, $003300, $333300, $993300, $993366, $333399, $333333);
  { 既定のテーマ（Office）：lt1・dk1・lt2・dk2・accent1〜6・hlink・folHlink の、Excel の番号の順 }
  XlDefaultTheme: array[0..11] of Cardinal = ($FFFFFF, $000000, $E7E6E6, $44546A, $4472C4, $ED7D31, $A5A5A5, $FFC000, $5B9BD5,
    $70AD47, $0563C1, $954F72);

function XlRgbToColor(ARgb: Cardinal): TCsColor;
begin
  Result := CsRGB((ARgb shr 16) and $FF, (ARgb shr 8) and $FF, ARgb and $FF);
end;

{ DOM：前置き（a:）を除いた名前 }
function XlLocal(ANode: TDOMNode): string;
var
  P: Integer;
begin
  Result := ANode.NodeName;
  P := Pos(':', Result);
  if P > 0 then Result := Copy(Result, P + 1, MaxInt);
end;

function XlChild(AParent: TDOMNode; const AName: string): TDOMElement;
var
  N: TDOMNode;
begin
  Result := nil;
  if AParent = nil then Exit;
  N := AParent.FirstChild;
  while N <> nil do
  begin
    if (N.NodeType = ELEMENT_NODE) and (XlLocal(N) = AName) then begin Result := TDOMElement(N); Exit; end;
    N := N.NextSibling;
  end;
end;

function XlAttr(AElem: TDOMNode; const AName: string; const ADef: string = ''): string;
begin
  Result := ADef;
  if (AElem <> nil) and (AElem is TDOMElement) and TDOMElement(AElem).hasAttribute(UTF8ToUTF16(AName)) then
    Result := UTF16ToUTF8(TDOMElement(AElem).GetAttribute(UTF8ToUTF16(AName)));
end;

function XlAttrInt(AElem: TDOMNode; const AName: string; ADef: Integer): Integer;
begin
  Result := StrToIntDef(XlAttr(AElem, AName), ADef);
end;

function XlAttrFloat(AElem: TDOMNode; const AName: string; ADef: Double): Double;
begin
  if not CsTryFloat(XlAttr(AElem, AName), Result) then Result := ADef;
end;

function XlAttrBool(AElem: TDOMNode; const AName: string; ADef: Boolean): Boolean;
var
  S: string;
begin
  S := LowerCase(XlAttr(AElem, AName));
  if S = '' then Result := ADef else Result := (S = '1') or (S = 'true');
end;

{ 要素の中の文字を、すべてつなぐ（<t> の並び。リッチテキストの <r> も） }
function XlText(AElem: TDOMNode; var ARich: Boolean): string;
var
  N: TDOMNode;
begin
  Result := '';
  if AElem = nil then Exit;
  N := AElem.FirstChild;
  while N <> nil do
  begin
    if N.NodeType = ELEMENT_NODE then
    begin
      if XlLocal(N) = 't' then Result := Result + UTF16ToUTF8(N.TextContent)
      else if XlLocal(N) = 'r' then begin ARich := True; Result := Result + XlText(N, ARich); end
      else if XlLocal(N) = 'si' then Result := Result + XlText(N, ARich);
    end;
    N := N.NextSibling;
  end;
end;

{ _xHHHH_ を、文字に戻す }
function XlUnesc(const S: string): string;
var
  I, V: Integer;
begin
  if Pos('_x', S) = 0 then begin Result := S; Exit; end;
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '_') and (I + 6 <= Length(S)) and (S[I + 1] = 'x') and (S[I + 6] = '_') and TryStrToInt('$' + Copy(S, I + 2, 4), V) then
    begin
      Result := Result + UTF16ToUTF8(WideChar(V));
      Inc(I, 7);
    end
    else begin Result := Result + S[I]; Inc(I); end;
  end;
end;

{ 属性の文字を、数・真偽にする（XlAttrInt・XlAttrFloat・XlAttrBool と同じ決まり。段階 P4 で、木と順に読むの両方が使う） }
function XsInt(const S: string; ADef: Integer): Integer;
begin
  Result := StrToIntDef(S, ADef);
end;

function XsFloat(const S: string; ADef: Double): Double;
begin
  if not CsTryFloat(S, Result) then Result := ADef;
end;

function XsBool(const S: string; ADef: Boolean): Boolean;
var
  L: string;
begin
  L := LowerCase(S);
  if L = '' then Result := ADef else Result := (L = '1') or (L = 'true');
end;

{ DOM：前置き（r: など）を除いた名前が ALocal の属性（段階 F4） }
function XlAttrLocal(AElem: TDOMNode; const ALocal: string): string;
var
  K: Integer;
  Nm: string;
begin
  Result := '';
  if (AElem = nil) or not (AElem is TDOMElement) then Exit;
  for K := 0 to AElem.Attributes.Length - 1 do
  begin
    Nm := UTF16ToUTF8(AElem.Attributes[K].NodeName);
    if (Length(Nm) > Length(ALocal)) and (Copy(Nm, Length(Nm) - Length(ALocal), MaxInt) = ':' + ALocal) then
      Exit(UTF16ToUTF8(AElem.Attributes[K].NodeValue));
  end;
end;

{ DOM：属性があるか }
function XlHas(AElem: TDOMNode; const AName: string): Boolean;
begin
  Result := (AElem <> nil) and (AElem is TDOMElement) and TDOMElement(AElem).hasAttribute(AName);
end;

{ ---------- 段階 P4：XML を、木を作らずに、前から順に読む ----------
  laz2_xmlread（ReadXMLFile、空白を残さない設定）と同じ文字を返す：
  - 開始タグのすぐあとの空白は、読み飛ばす。空白だけの文字のかたまりは、捨てる（文字の参照があれば、空白ではない）
  - 文字の中の改行（CR LF・CR）は LF。属性の中のタブ・CR・LF は、1 つずつ空白
  - CDATA は文字として返す。コメント・処理命令は、読み飛ばす
  正しくない・自信のない形（DOCTYPE・知らない実体参照・閉じないタグなど）は EXlPull：呼んだ側が、木で読み直す
  （誤りの文は、木で読んだときのもの） }
type
  EXlPull = class(Exception);
  TXlTok = (xtStart, xtEnd, xtText, xtEof);

  TXlPullAtt = record
    NS, NL, VS, VL: Integer;          // 名前・値の位置（FB の中）
    Raw: Boolean;                     // 値に、& もタブ・改行もない（そのまま写せる）
  end;

  TXlPull = class
  private
    FB: PChar;                        // 中身（UTF-8。終わりに #0 はない）
    FLen, FP: Integer;                // FP：次に読む位置（0 から）
    FNameS, FNameL, FLocS: Integer;   // 今のタグの名前（前置きつき）と、前置きを除いた名前の始め
    FAtt: array of TXlPullAtt;
    FAttN: Integer;
    FStk: array of TPoint;            // 開いているタグの名前（X：始め・Y：長さ）
    FDepth: Integer;
    FPendEnd: Boolean;                // <a/> の、作った終了タグをまだ返していない
    FSkipWs: Boolean;                 // 開始タグのすぐあと
    FKeepWs: Boolean;                 // 空白を残して読む（ReadTextWs の中）
    FRootDone: Boolean;
    function Decode(AFrom, AL: Integer; AAttr, AEnt: Boolean): string;
    procedure ReadName;
    procedure ParseStart;
    procedure ParseEnd;
    function ParseText: Boolean;
    function SameAt(AFrom: Integer; const AText: string): Boolean;
  public
    Tok: TXlTok;
    Text: string;                     // xtText の文字
    constructor Create(ABuf: PChar; ALen: Integer);
    procedure Bad;
    function Next: TXlTok;
    function IsName(const AName: string): Boolean;   // 前置き（x: など）を除いた名前が AName
    function Local: string;
    function HasAttr(const AName: string): Boolean;  // 属性の名前は、前置きも含めて同じもの（XlAttr と同じ）
    function Attr(const AName: string; const ADef: string = ''): string;
    function AttrLocal(const ALocal: string): string;   // 前置き（r: など）を除いた名前が ALocal の属性（段階 F4）
    function NextChild: Boolean;      // 今の要素の、次の子の要素へ（False：今の要素の終わり）
    procedure Skip;                   // 今の開始タグの要素を、終わりまで読み飛ばす
    function ReadText: string;        // 今の開始タグの要素の中の文字を、すべてつなぐ（TextContent と同じ）
    function ReadTextWs: string;      // ReadText の、空白を残すもの（<t>・文字の <v>。Excel の xml:space="preserve"）
  end;

constructor TXlPull.Create(ABuf: PChar; ALen: Integer);
begin
  inherited Create;
  FB := ABuf;
  FLen := ALen;
  SetLength(FAtt, 8);
  SetLength(FStk, 16);
end;

procedure TXlPull.Bad;
begin
  raise EXlPull.Create('xml');
end;

function TXlPull.SameAt(AFrom: Integer; const AText: string): Boolean;
begin
  Result := (AFrom + Length(AText) <= FLen) and CompareMem(@FB[AFrom], PChar(AText), Length(AText));
end;

procedure XlPutUtf8(ACode: Cardinal; var R: string; var O: Integer);
begin
  if ACode < $80 then
  begin
    Inc(O); R[O] := Chr(ACode);
  end
  else if ACode < $800 then
  begin
    Inc(O); R[O] := Chr($C0 or (ACode shr 6));
    Inc(O); R[O] := Chr($80 or (ACode and $3F));
  end
  else if ACode < $10000 then
  begin
    Inc(O); R[O] := Chr($E0 or (ACode shr 12));
    Inc(O); R[O] := Chr($80 or ((ACode shr 6) and $3F));
    Inc(O); R[O] := Chr($80 or (ACode and $3F));
  end
  else
  begin
    Inc(O); R[O] := Chr($F0 or (ACode shr 18));
    Inc(O); R[O] := Chr($80 or ((ACode shr 12) and $3F));
    Inc(O); R[O] := Chr($80 or ((ACode shr 6) and $3F));
    Inc(O); R[O] := Chr($80 or (ACode and $3F));
  end;
end;

{ 文字（AAttr：属性の値）を、実体参照・改行を直して返す。AEnt = False は CDATA（参照を読まない）。結果は、元より長くならない }
function TXlPull.Decode(AFrom, AL: Integer; AAttr, AEnt: Boolean): string;
var
  I, E, J, O: Integer;
  Ch: Char;
  V: Cardinal;
  Nm: string;
begin
  SetLength(Result, AL);
  O := 0;
  I := AFrom;
  E := AFrom + AL;
  while I < E do
  begin
    Ch := FB[I];
    if (Ch = '&') and AEnt then
    begin
      J := I + 1;
      while (J < E) and (FB[J] <> ';') and (J - I < 12) do Inc(J);
      if (J >= E) or (FB[J] <> ';') then Bad;
      SetString(Nm, @FB[I + 1], J - I - 1);
      if (Nm <> '') and (Nm[1] = '#') then
      begin
        V := 0;
        if (Length(Nm) > 2) and (Nm[2] = 'x') then
        begin
          if Length(Nm) > 8 then Bad;
          for J := 3 to Length(Nm) do
            case Nm[J] of
              '0'..'9': V := V * 16 + Cardinal(Ord(Nm[J]) - Ord('0'));
              'a'..'f': V := V * 16 + Cardinal(Ord(Nm[J]) - Ord('a') + 10);
              'A'..'F': V := V * 16 + Cardinal(Ord(Nm[J]) - Ord('A') + 10);
            else Bad;
            end;
        end
        else
        begin
          if (Length(Nm) < 2) or (Length(Nm) > 8) then Bad;
          for J := 2 to Length(Nm) do
            if Nm[J] in ['0'..'9'] then V := V * 10 + Cardinal(Ord(Nm[J]) - Ord('0')) else Bad;
        end;
        if not ((V = 9) or (V = 10) or (V = 13) or ((V >= $20) and (V <= $D7FF)) or ((V >= $E000) and (V <= $FFFD)) or
           ((V >= $10000) and (V <= $10FFFF))) then Bad;
        XlPutUtf8(V, Result, O);
      end
      else if Nm = 'lt' then begin Inc(O); Result[O] := '<'; end
      else if Nm = 'gt' then begin Inc(O); Result[O] := '>'; end
      else if Nm = 'amp' then begin Inc(O); Result[O] := '&'; end
      else if Nm = 'quot' then begin Inc(O); Result[O] := '"'; end
      else if Nm = 'apos' then begin Inc(O); Result[O] := ''''; end
      else Bad;
      I := I + Length(Nm) + 2;
      Continue;
    end;
    if AAttr then
    begin
      if Ch in [#9, #10, #13] then Ch := ' ';
    end
    else if Ch = #13 then
    begin
      Ch := #10;
      if (I + 1 < E) and (FB[I + 1] = #10) then Inc(I);
    end;
    Inc(O);
    Result[O] := Ch;
    Inc(I);
  end;
  SetLength(Result, O);
end;

procedure TXlPull.ReadName;
var
  S: Integer;
begin
  S := FP;
  if (FP >= FLen) or not ((FB[FP] in ['A'..'Z', 'a'..'z', '_', ':']) or (Ord(FB[FP]) >= $80)) then Bad;
  FLocS := S;
  while (FP < FLen) and not (FB[FP] in [' ', #9, #10, #13, '/', '>', '=', '<', '"', '''']) do
  begin
    if (FB[FP] = ':') and (FLocS = S) then FLocS := FP + 1;
    Inc(FP);
  end;
  FNameS := S;
  FNameL := FP - S;
end;

procedure TXlPull.ParseStart;
var
  Ws, Raw: Boolean;
  NS, NL, VS, J: Integer;
  Q: Char;
begin
  Inc(FP);                                         // <
  ReadName;
  FAttN := 0;
  repeat
    Ws := False;
    while (FP < FLen) and (FB[FP] in [' ', #9, #10, #13]) do begin Inc(FP); Ws := True; end;
    if FP >= FLen then Bad;
    if FB[FP] = '>' then
    begin
      Inc(FP);
      FSkipWs := True;
      Break;
    end;
    if FB[FP] = '/' then
    begin
      if (FP + 1 >= FLen) or (FB[FP + 1] <> '>') then Bad;
      Inc(FP, 2);
      FPendEnd := True;
      Break;
    end;
    if not Ws then Bad;
    NS := FP;
    while (FP < FLen) and not (FB[FP] in [' ', #9, #10, #13, '/', '>', '=', '<', '"', '''']) do Inc(FP);
    NL := FP - NS;
    if NL = 0 then Bad;
    while (FP < FLen) and (FB[FP] in [' ', #9, #10, #13]) do Inc(FP);
    if (FP >= FLen) or (FB[FP] <> '=') then Bad;
    Inc(FP);
    while (FP < FLen) and (FB[FP] in [' ', #9, #10, #13]) do Inc(FP);
    if (FP >= FLen) or not (FB[FP] in ['"', '''']) then Bad;
    Q := FB[FP];
    Inc(FP);
    VS := FP;
    Raw := True;
    while (FP < FLen) and (FB[FP] <> Q) do
    begin
      case FB[FP] of
        '<', #0..#8, #11, #12, #14..#31: Bad;
        '&', #9, #10, #13: Raw := False;
      end;
      Inc(FP);
    end;
    if FP >= FLen then Bad;
    for J := 0 to FAttN - 1 do
      if (FAtt[J].NL = NL) and CompareMem(@FB[FAtt[J].NS], @FB[NS], NL) then Bad;   // 同じ名前の属性
    if FAttN >= Length(FAtt) then SetLength(FAtt, FAttN * 2);
    FAtt[FAttN].NS := NS;
    FAtt[FAttN].NL := NL;
    FAtt[FAttN].VS := VS;
    FAtt[FAttN].VL := FP - VS;
    FAtt[FAttN].Raw := Raw;
    Inc(FAttN);
    Inc(FP);                                       // 閉じの引用符
  until False;
  if FDepth >= Length(FStk) then SetLength(FStk, FDepth * 2);
  FStk[FDepth].X := FNameS;
  FStk[FDepth].Y := FNameL;
  Inc(FDepth);
end;

procedure TXlPull.ParseEnd;
begin
  Inc(FP, 2);                                      // </
  ReadName;
  while (FP < FLen) and (FB[FP] in [' ', #9, #10, #13]) do Inc(FP);
  if (FP >= FLen) or (FB[FP] <> '>') then Bad;
  Inc(FP);
  if (FDepth = 0) or (FStk[FDepth - 1].Y <> FNameL) or not CompareMem(@FB[FStk[FDepth - 1].X], @FB[FNameS], FNameL) then Bad;
  Dec(FDepth);
  FAttN := 0;
  if FDepth = 0 then FRootDone := True;
end;

{ 次の < までの文字。空白だけなら False（捨てる） }
function TXlPull.ParseText: Boolean;
var
  S: Integer;
  NonWs, Raw: Boolean;
begin
  S := FP;
  NonWs := False;
  Raw := True;
  while (FP < FLen) and (FB[FP] <> '<') do
  begin
    case FB[FP] of
      ' ', #9, #10: ;
      #13: Raw := False;
      '&': begin Raw := False; NonWs := True; end;
      '>':
        begin
          if (FP >= S + 2) and (FB[FP - 1] = ']') and (FB[FP - 2] = ']') then Bad;
          NonWs := True;
        end;
      #0..#8, #11, #12, #14..#31: Bad;
    else
      NonWs := True;
    end;
    Inc(FP);
  end;
  Result := NonWs or (FKeepWs and (FP > S));
  if not Result then Exit;
  if FDepth = 0 then Bad;                          // 根の外の文字
  if Raw then SetString(Text, @FB[S], FP - S)
  else Text := Decode(S, FP - S, False, True);
end;

function TXlPull.Next: TXlTok;
var
  Q: Integer;
begin
  if FPendEnd then
  begin
    FPendEnd := False;
    FAttN := 0;
    Dec(FDepth);
    if FDepth = 0 then FRootDone := True;
    Tok := xtEnd;
    Exit(Tok);
  end;
  if FSkipWs then
  begin
    FSkipWs := False;
    if not FKeepWs then
      while (FP < FLen) and (FB[FP] in [' ', #9, #10, #13]) do Inc(FP);
  end;
  repeat
    if FP >= FLen then
    begin
      if (FDepth > 0) or not FRootDone then Bad;
      Tok := xtEof;
      Exit(Tok);
    end;
    if FB[FP] <> '<' then
    begin
      if ParseText then
      begin
        Tok := xtText;
        Exit(Tok);
      end;
      Continue;
    end;
    if FP + 1 >= FLen then Bad;
    case FB[FP + 1] of
      '/':
        begin
          ParseEnd;
          Tok := xtEnd;
          Exit(Tok);
        end;
      '?':
        begin
          { 処理命令。<?xml は、先頭（宣言）だけ }
          if (FP > 0) and SameAt(FP, '<?xml') and (FP + 5 < FLen) and (FB[FP + 5] in [' ', #9, #10, #13, '?']) then Bad;
          Q := FP + 2;
          while (Q + 1 < FLen) and not ((FB[Q] = '?') and (FB[Q + 1] = '>')) do Inc(Q);
          if Q + 1 >= FLen then Bad;
          FP := Q + 2;
        end;
      '!':
        if SameAt(FP, '<!--') then
        begin
          Q := FP + 4;
          while (Q + 2 < FLen) and not ((FB[Q] = '-') and (FB[Q + 1] = '-') and (FB[Q + 2] = '>')) do Inc(Q);
          if Q + 2 >= FLen then Bad;
          FP := Q + 3;
        end
        else if SameAt(FP, '<![CDATA[') then
        begin
          if FDepth = 0 then Bad;
          Q := FP + 9;
          while (Q + 2 < FLen) and not ((FB[Q] = ']') and (FB[Q + 1] = ']') and (FB[Q + 2] = '>')) do
          begin
            if FB[Q] in [#0..#8, #11, #12, #14..#31] then Bad;
            Inc(Q);
          end;
          if Q + 2 >= FLen then Bad;
          Text := Decode(FP + 9, Q - FP - 9, False, False);
          FP := Q + 3;
          Tok := xtText;
          Exit(Tok);
        end
        else Bad;                                  // DOCTYPE など
    else
      if FRootDone then Bad;                       // 2 つ目の根
      ParseStart;
      Tok := xtStart;
      Exit(Tok);
    end;
  until False;
end;

function TXlPull.IsName(const AName: string): Boolean;
var
  L: Integer;
begin
  L := FNameS + FNameL - FLocS;
  Result := (L = Length(AName)) and ((L = 0) or CompareMem(@FB[FLocS], PChar(AName), L));
end;

function TXlPull.Local: string;
begin
  SetString(Result, @FB[FLocS], FNameS + FNameL - FLocS);
end;

function TXlPull.HasAttr(const AName: string): Boolean;
var
  J: Integer;
begin
  for J := 0 to FAttN - 1 do
    if (FAtt[J].NL = Length(AName)) and CompareMem(@FB[FAtt[J].NS], PChar(AName), FAtt[J].NL) then Exit(True);
  Result := False;
end;

function TXlPull.Attr(const AName: string; const ADef: string): string;
var
  J: Integer;
begin
  for J := 0 to FAttN - 1 do
    if (FAtt[J].NL = Length(AName)) and CompareMem(@FB[FAtt[J].NS], PChar(AName), FAtt[J].NL) then
    begin
      if FAtt[J].Raw then SetString(Result, @FB[FAtt[J].VS], FAtt[J].VL)
      else Result := Decode(FAtt[J].VS, FAtt[J].VL, True, True);
      Exit;
    end;
  Result := ADef;
end;

function TXlPull.AttrLocal(const ALocal: string): string;
var
  J, L: Integer;
begin
  L := Length(ALocal);
  for J := 0 to FAttN - 1 do
    if (FAtt[J].NL > L) and (FB[FAtt[J].NS + FAtt[J].NL - L - 1] = ':') and
       CompareMem(@FB[FAtt[J].NS + FAtt[J].NL - L], PChar(ALocal), L) then
    begin
      if FAtt[J].Raw then SetString(Result, @FB[FAtt[J].VS], FAtt[J].VL)
      else Result := Decode(FAtt[J].VS, FAtt[J].VL, True, True);
      Exit;
    end;
  Result := '';
end;

function TXlPull.NextChild: Boolean;
begin
  repeat
    case Next of
      xtStart: Exit(True);
      xtEnd: Exit(False);
      xtEof: Bad;
    end;
  until False;
end;

procedure TXlPull.Skip;
var
  D: Integer;
begin
  D := 1;
  repeat
    case Next of
      xtStart: Inc(D);
      xtEnd: Dec(D);
      xtEof: Bad;
    end;
  until D = 0;
end;

function TXlPull.ReadText: string;
var
  D: Integer;
begin
  Result := '';
  D := 1;
  repeat
    case Next of
      xtText: Result := Result + Text;
      xtStart: Inc(D);
      xtEnd: Dec(D);
      xtEof: Bad;
    end;
  until D = 0;
end;

{ 段階 F10 で見つけた xlsx の 3 点：文字の先頭の空白・空白だけの文字を残す }
function TXlPull.ReadTextWs: string;
begin
  FKeepWs := True;
  try
    Result := ReadText;
  finally
    FKeepWs := False;
  end;
end;

{ 空白を残して読んだ木の文字を、残さない読み方と同じにする（先頭の空白を除く。空白だけなら空） }
function XlNoWs(const S: string): string;
var
  I: Integer;
begin
  I := 1;
  while (I <= Length(S)) and (S[I] in [' ', #9, #10, #13]) do Inc(I);
  if I = 1 then Result := S else Result := Copy(S, I, MaxInt);
end;

{ 順に読めるか：UTF-8（宣言がない・utf-8）で、正しい UTF-8 の並び・使えない制御文字がない。AStart：BOM のあと。
  ほかの文字コード・誤りのある中身は、木で読む（誤りの文も、前と同じ） }
function XlPullable(ABuf: PChar; ALen: Integer; out AStart: Integer): Boolean;
var
  I, E, N: Integer;
  B: Byte;
  Enc: string;
  Q: Char;
begin
  Result := False;
  AStart := 0;
  if (ALen >= 2) and (((ABuf[0] = #$FE) and (ABuf[1] = #$FF)) or ((ABuf[0] = #$FF) and (ABuf[1] = #$FE))) then Exit;
  if (ALen >= 3) and (ABuf[0] = #$EF) and (ABuf[1] = #$BB) and (ABuf[2] = #$BF) then AStart := 3;
  { 宣言の encoding }
  if (ALen - AStart >= 6) and CompareMem(@ABuf[AStart], PChar('<?xml'), 5) then
  begin
    I := AStart + 5;
    while (I + 1 < ALen) and not ((ABuf[I] = '?') and (ABuf[I + 1] = '>')) do
    begin
      if (ABuf[I] = 'e') and (I + 8 < ALen) and CompareMem(@ABuf[I], PChar('encoding'), 8) then
      begin
        E := I + 8;
        while (E < ALen) and (ABuf[E] in [' ', #9, #10, #13, '=']) do Inc(E);
        if (E >= ALen) or not (ABuf[E] in ['"', '''']) then Exit;
        Q := ABuf[E];
        Inc(E);
        N := E;
        while (N < ALen) and (ABuf[N] <> Q) and (N - E < 40) do Inc(N);
        SetString(Enc, @ABuf[E], N - E);
        if not SameText(Enc, 'utf-8') then Exit;
        Break;
      end;
      Inc(I);
    end;
  end;
  { UTF-8 の並びと、使えない文字（制御文字・サロゲート・U+FFFE・U+FFFF） }
  I := AStart;
  while I < ALen do
  begin
    B := Byte(ABuf[I]);
    if B < $80 then
    begin
      if (B < $20) and not (B in [9, 10, 13]) then Exit;
      Inc(I);
    end
    else if (B >= $C2) and (B <= $DF) then
    begin
      if (I + 1 >= ALen) or (Byte(ABuf[I + 1]) and $C0 <> $80) then Exit;
      Inc(I, 2);
    end
    else if (B >= $E0) and (B <= $EF) then
    begin
      if (I + 2 >= ALen) or (Byte(ABuf[I + 1]) and $C0 <> $80) or (Byte(ABuf[I + 2]) and $C0 <> $80) then Exit;
      if (B = $E0) and (Byte(ABuf[I + 1]) < $A0) then Exit;                 // 短くできる並び
      if (B = $ED) and (Byte(ABuf[I + 1]) >= $A0) then Exit;                // サロゲート
      if (B = $EF) and (Byte(ABuf[I + 1]) = $BF) and (Byte(ABuf[I + 2]) >= $BE) then Exit;   // U+FFFE・U+FFFF
      Inc(I, 3);
    end
    else if (B >= $F0) and (B <= $F4) then
    begin
      if (I + 3 >= ALen) or (Byte(ABuf[I + 1]) and $C0 <> $80) or (Byte(ABuf[I + 2]) and $C0 <> $80) or
         (Byte(ABuf[I + 3]) and $C0 <> $80) then Exit;
      if (B = $F0) and (Byte(ABuf[I + 1]) < $90) then Exit;
      if (B = $F4) and (Byte(ABuf[I + 1]) >= $90) then Exit;
      Inc(I, 4);
    end
    else Exit;
  end;
  Result := True;
end;

{ XlText と同じ：今の開始タグの要素の中の <t> をつなぐ（<r> は ARich。<si> の中も。ふりがな <rPh> などは除く） }
function PullXlText(X: TXlPull; var ARich: Boolean): string;
begin
  Result := '';
  while X.NextChild do
    if X.IsName('t') then Result := Result + X.ReadTextWs
    else if X.IsName('r') then
    begin
      ARich := True;
      Result := Result + PullXlText(X, ARich);
    end
    else if X.IsName('si') then Result := Result + PullXlText(X, ARich)
    else X.Skip;
end;

type
  TXlFont = record
    Name: string;
    Size: Double;
    B, I, Strike: Boolean;
    U: TCsUnderline;
    Script: TCsFontScript;
    Color: TCsColor;
  end;
  TXlFill = record
    Pattern: TCsFillPattern;
    None_: Boolean;
    Fg, Bg: TCsColor;
  end;
  TXlBorder = record
    B: array[0..3] of TCsBorder;
    Diag: TCsBorder;
    Up, Down: Boolean;
  end;

  { 1 つの xlsx の読み込みの状態 }
  TXlReader = class
  public
    Files: TStringList;                 // 名前（小文字）→ TMemoryStream
    Report: TCsXlsxReport;
    ChartParts: TStringList;            // グラフの部品の名前（小文字）。読み手が開いた（PartDoc）ものは外す。残りは「持てないもの」に数える
    ObjNotes: TStringList;              // 図の中の物で、捨てた・近似した点（1 つのシートを読む間だけ）
    Theme: array[0..11] of Cardinal;
    Date1904: Boolean;
    SharedStr: array of string;
    SharedRich: array of string;        // 段階 F9：共有文字列のリッチテキスト（CsRichEncode の形。ふつうの文字は ''）
    SharedRaw: array of string;         // 共有文字列のセルの Raw（#0 の後ろ。'' はまだ決めていない）
    Styles: array of TCsStyle;          // xf の番号 → 書式
    DefFontName: string;
    DefFontSize: Double;
    NumFmts: TStringList;
    CmtFound: Boolean;                  // 段階 F3：今のシートのコメントを読めた（legacyDrawing を報告しない）
    DrawPath: string;                   // 段階 F9：今のシートの図（drawingN.xml）
    DrawFound: Boolean;                 // 段階 F9：図を読めた（drawing を報告しない。画像でないものは、別に数える）
    LinkRels: TStringList;              // 段階 F4：今のシートの関係のうち、ハイパーリンク（Id=Target）
    Dxfs: array of TCsStylePatch;       // 段階 F5：条件付き書式の書式（dxf の番号の順）
    constructor Create;
    destructor Destroy; override;
    procedure Unzip(const AFileName: string);
    function Doc(const AName: string; APreserve: Boolean = False): TXMLDocument;
    function Resolve(AColor: TDOMElement; ADefault: TCsColor): TCsColor;
    function ResolveA(const AAuto, ARgb, AIdx, ATheme, ATint: string; ADefault: TCsColor): TCsColor;
    procedure LoadTheme;
    procedure RunProp(var R: TCsRichRun; const ALocal, AVal, AAuto, ARgb, AIdx, ATheme, ATint: string);
    function PullSi(X: TXlPull; out ARich: string): string;
    function DomSi(ASi: TDOMNode; out ARich: string): string;
    procedure LoadSharedStrings;
    procedure LoadStyles;
    function LoadDxf(AElem: TDOMNode): TCsStylePatch;
    procedure OnCreate(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
    procedure OnDone(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
  end;

constructor TXlReader.Create;
begin
  inherited Create;
  Files := TStringList.Create;
  Files.CaseSensitive := False;
  Files.OwnsObjects := True;
  NumFmts := TStringList.Create;
  Report := TCsXlsxReport.Create;
  ObjNotes := TStringList.Create;
  ChartParts := TStringList.Create;
  LinkRels := TStringList.Create;
end;

destructor TXlReader.Destroy;
begin
  Files.Free;
  NumFmts.Free;
  Report.Free;
  ObjNotes.Free;
  ChartParts.Free;
  LinkRels.Free;
  inherited Destroy;
end;

procedure TXlReader.OnCreate(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream := TMemoryStream.Create;
end;

procedure TXlReader.OnDone(Sender: TObject; var AStream: TStream; AItem: TFullZipFileEntry);
begin
  AStream.Position := 0;
  Files.AddObject(string(AItem.ArchiveFileName), AStream);
  AStream := nil;                    // 持ち主は、Files
end;

procedure TXlReader.Unzip(const AFileName: string);
var
  U: TUnZipper;
begin
  U := TUnZipper.Create;
  try
    U.FileName := AFileName;
    U.OnCreateStream := @OnCreate;
    U.OnDoneStream := @OnDone;
    try
      U.UnZipAllFiles;
    except
      on E: Exception do raise ECsFormat.Create(rsCannotReadAsXlsxZip + E.Message);
    end;
  finally
    U.Free;
  end;
end;

{ パーツを、XML として読む。なければ nil。呼び出した側が、解放する }
function TXlReader.Doc(const AName: string; APreserve: Boolean): TXMLDocument;
var
  I: Integer;
  M: TMemoryStream;
begin
  Result := nil;
  I := Files.IndexOf(AName);
  if I < 0 then Exit;
  M := TMemoryStream(Files.Objects[I]);
  M.Position := 0;
  try
    if APreserve then ReadXMLFile(Result, M, [xrfPreserveWhiteSpace]) else ReadXMLFile(Result, M);
  except
    on E: Exception do raise ECsFormat.Create(AName + rsCannotReadAsXML + E.Message);
  end;
end;

{ 色の要素（rgb・theme＋tint・indexed・auto）を、RGB にする }
function TXlReader.Resolve(AColor: TDOMElement; ADefault: TCsColor): TCsColor;
begin
  if AColor = nil then Exit(ADefault);
  Result := ResolveA(XlAttr(AColor, 'auto'), XlAttr(AColor, 'rgb'), XlAttr(AColor, 'indexed'), XlAttr(AColor, 'theme'),
    XlAttr(AColor, 'tint'), ADefault);
end;

{ 色の属性（auto・rgb・indexed・theme・tint）から（段階 F5：順に読む道でも使う） }
function TXlReader.ResolveA(const AAuto, ARgb, AIdx, ATheme, ATint: string; ADefault: TCsColor): TCsColor;
var
  S: string;
  V: Cardinal;
  Th: Integer;
  Tint: Double;
  R, G, B: Integer;
  H, L, Sat, C, X, M, Mx, Mn: Double;
  Idx: Integer;
  Q: Int64;

  procedure ToHsl;
  begin
    Mx := Max(R, Max(G, B)) / 255;
    Mn := Min(R, Min(G, B)) / 255;
    L := (Mx + Mn) / 2;
    if Mx = Mn then begin H := 0; Sat := 0; end
    else
    begin
      C := Mx - Mn;
      if L > 0.5 then Sat := C / (2 - Mx - Mn) else Sat := C / (Mx + Mn);
      if Mx = R / 255 then H := ((G - B) / 255) / C + IfThen(G < B, 6, 0)
      else if Mx = G / 255 then H := ((B - R) / 255) / C + 2
      else H := ((R - G) / 255) / C + 4;
      H := H / 6;
    end;
  end;

  function Hue(P, Q, T: Double): Double;
  begin
    if T < 0 then T := T + 1;
    if T > 1 then T := T - 1;
    if T < 1 / 6 then Result := P + (Q - P) * 6 * T
    else if T < 1 / 2 then Result := Q
    else if T < 2 / 3 then Result := P + (Q - P) * (2 / 3 - T) * 6
    else Result := P;
  end;

  procedure FromHsl;
  var
    P, Q: Double;
  begin
    if Sat = 0 then begin R := Round(L * 255); G := R; B := R; end
    else
    begin
      if L < 0.5 then Q := L * (1 + Sat) else Q := L + Sat - L * Sat;
      P := 2 * L - Q;
      R := Round(Hue(P, Q, H + 1 / 3) * 255);
      G := Round(Hue(P, Q, H) * 255);
      B := Round(Hue(P, Q, H - 1 / 3) * 255);
    end;
  end;

begin
  Result := ADefault;
  if (LowerCase(AAuto) = '1') or (LowerCase(AAuto) = 'true') then begin Result := CsClDefault; Exit; end;
  S := ARgb;
  if S <> '' then
  begin
    if TryStrToInt64('$' + S, Q) then Result := XlRgbToColor(Q and $FFFFFF);
    Exit;
  end;
  S := AIdx;
  if S <> '' then
  begin
    Idx := StrToIntDef(S, 64);
    if (Idx >= 0) and (Idx <= 63) then Result := XlRgbToColor(XlIndexed[Idx]) else Result := CsClDefault;
    Exit;
  end;
  S := ATheme;
  if S <> '' then
  begin
    Th := EnsureRange(StrToIntDef(S, 1), 0, 11);
    V := Theme[Th];
    Tint := StrToFloatDef(ATint, 0, CsFS);
    if Tint <> 0 then
    begin
      R := (V shr 16) and $FF; G := (V shr 8) and $FF; B := V and $FF;
      ToHsl;
      if Tint < 0 then L := L * (1 + Tint) else L := L * (1 - Tint) + Tint;
      L := EnsureRange(L, 0, 1);
      FromHsl;
      V := (Cardinal(EnsureRange(R, 0, 255)) shl 16) or (Cardinal(EnsureRange(G, 0, 255)) shl 8) or Cardinal(EnsureRange(B, 0, 255));
    end;
    Result := XlRgbToColor(V);
  end;
end;

procedure TXlReader.LoadTheme;
var
  D: TXMLDocument;
  Sch, N: TDOMNode;
  I, K: Integer;
  S: string;
  V: Int64;
const
  Order: array[0..11] of string = ('lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', 'accent4', 'accent5', 'accent6', 'hlink', 'folHlink');
begin
  for I := 0 to 11 do Theme[I] := XlDefaultTheme[I];
  D := Doc('xl/theme/theme1.xml');
  if D = nil then Exit;
  try
    Sch := D.DocumentElement;
    Sch := XlChild(XlChild(Sch, 'themeElements'), 'clrScheme');
    if Sch = nil then Exit;
    for I := 0 to 11 do
    begin
      N := XlChild(Sch, Order[I]);
      if N = nil then Continue;
      K := 0;
      S := '';
      if XlChild(N, 'srgbClr') <> nil then S := XlAttr(XlChild(N, 'srgbClr'), 'val')
      else if XlChild(N, 'sysClr') <> nil then S := XlAttr(XlChild(N, 'sysClr'), 'lastClr');
      if (S <> '') and TryStrToInt64('$' + S, V) then Theme[I] := Cardinal(V and $FFFFFF);
    end;
  finally
    D.Free;
  end;
end;

{ 段階 F9：リッチテキストの 1 つの書式（rPr の子）を、並びに入れる }
procedure TXlReader.RunProp(var R: TCsRichRun; const ALocal, AVal, AAuto, ARgb, AIdx, ATheme, ATint: string);
var
  V: string;
  D: Double;
begin
  V := LowerCase(AVal);
  if ALocal = 'b' then R.Bold := (V = '') or (V = '1') or (V = 'true')
  else if ALocal = 'i' then R.Italic := (V = '') or (V = '1') or (V = 'true')
  else if ALocal = 'strike' then R.Strike := (V = '') or (V = '1') or (V = 'true')
  else if ALocal = 'u' then
  begin
    if V = 'double' then R.Underline := ulDouble
    else if V = 'singleaccounting' then R.Underline := ulSingleAccounting
    else if V = 'doubleaccounting' then R.Underline := ulDoubleAccounting
    else if V = 'none' then R.Underline := ulNone
    else R.Underline := ulSingle;
  end
  else if ALocal = 'vertAlign' then
  begin
    if V = 'superscript' then R.Script := fvSuperscript
    else if V = 'subscript' then R.Script := fvSubscript
    else R.Script := fvNormal;
  end
  else if ALocal = 'sz' then begin if CsTryFloat(AVal, D) and (D > 0) then R.FontSize := D; end
  else if ALocal = 'rFont' then R.FontName := AVal
  else if ALocal = 'color' then
  begin
    R.Color := ResolveA(AAuto, ARgb, AIdx, ATheme, ATint, CsClDefault);
    if (ATheme = '1') and (ATint = '') then R.Color := CsClDefault;
  end;
end;

{ 段階 F9：<si>（今の開始タグ）を読む。文字と、リッチテキストの並び（CsRichEncode の形。ふつうの文字は ''） }
function TXlReader.PullSi(X: TXlPull; out ARich: string): string;
var
  Runs: TCsRichRuns;
  R: TCsRichRun;
  T: string;
  Any: Boolean;
begin
  Result := '';
  ARich := '';
  Runs := nil;
  Any := False;
  while X.NextChild do
    if X.IsName('t') then Result := Result + XlUnesc(X.ReadTextWs)
    else if X.IsName('r') then
    begin
      R := CsRichRun(CsRichTextLen(Result), 0);
      T := '';
      while X.NextChild do
        if X.IsName('t') then T := T + XlUnesc(X.ReadTextWs)
        else if X.IsName('rPr') then
        begin
          R.HasFont := True;
          Any := True;
          while X.NextChild do
          begin
            RunProp(R, X.Local, X.Attr('val'), X.Attr('auto'), X.Attr('rgb'), X.Attr('indexed'), X.Attr('theme'), X.Attr('tint'));
            X.Skip;
          end;
        end
        else X.Skip;
      R.Len := CsRichTextLen(T);
      Result := Result + T;
      SetLength(Runs, Length(Runs) + 1);
      Runs[High(Runs)] := R;
    end
    else X.Skip;
  if Any then ARich := CsRichEncode(CsRichNormalize(Result, Runs));
end;

function TXlReader.DomSi(ASi: TDOMNode; out ARich: string): string;
var
  N, M, P: TDOMNode;
  Runs: TCsRichRuns;
  R: TCsRichRun;
  T: string;
  Any: Boolean;
begin
  Result := '';
  ARich := '';
  Runs := nil;
  Any := False;
  N := ASi.FirstChild;
  while N <> nil do
  begin
    if N.NodeType = ELEMENT_NODE then
      if XlLocal(N) = 't' then Result := Result + XlUnesc(UTF16ToUTF8(N.TextContent))
      else if XlLocal(N) = 'r' then
      begin
        R := CsRichRun(CsRichTextLen(Result), 0);
        T := '';
        M := N.FirstChild;
        while M <> nil do
        begin
          if M.NodeType = ELEMENT_NODE then
            if XlLocal(M) = 't' then T := T + XlUnesc(UTF16ToUTF8(M.TextContent))
            else if XlLocal(M) = 'rPr' then
            begin
              R.HasFont := True;
              Any := True;
              P := M.FirstChild;
              while P <> nil do
              begin
                if P.NodeType = ELEMENT_NODE then
                  RunProp(R, XlLocal(P), XlAttr(P, 'val'), XlAttr(P, 'auto'), XlAttr(P, 'rgb'), XlAttr(P, 'indexed'),
                    XlAttr(P, 'theme'), XlAttr(P, 'tint'));
                P := P.NextSibling;
              end;
            end;
          M := M.NextSibling;
        end;
        R.Len := CsRichTextLen(T);
        Result := Result + T;
        SetLength(Runs, Length(Runs) + 1);
        Runs[High(Runs)] := R;
      end;
    N := N.NextSibling;
  end;
  if Any then ARich := CsRichEncode(CsRichNormalize(Result, Runs));
end;

procedure TXlReader.LoadSharedStrings;
var
  D: TXMLDocument;
  N: TDOMNode;
  Rs: string;
  Done: Boolean;
  I, St, K: Integer;
  M: TMemoryStream;
  X: TXlPull;
begin
  SharedStr := nil;
  SharedRich := nil;
  I := Files.IndexOf('xl/sharedStrings.xml');
  if I < 0 then Exit;
  Done := False;
  K := 0;
  { 段階 P4：木を作らずに、順に読む（読めないときは、下の木で読む）。並びは、倍ずつ大きくする }
  M := TMemoryStream(Files.Objects[I]);
  if not CsXlsxUseDom and XlPullable(PChar(M.Memory), M.Size, St) then
  begin
    X := TXlPull.Create(PChar(M.Memory) + St, M.Size - St);
    try
      try
        if X.Next <> xtStart then X.Bad;
        while X.NextChild do
          if X.IsName('si') then
          begin
            if K >= Length(SharedStr) then
            begin
              SetLength(SharedStr, Max(64, K * 2));
              SetLength(SharedRich, Length(SharedStr));
            end;
            SharedStr[K] := PullSi(X, Rs);
            SharedRich[K] := Rs;
            Inc(K);
          end
          else X.Skip;
        if X.Next <> xtEof then X.Bad;
        Done := True;
      except
        on EXlPull do
        begin
          K := 0;
          SharedStr := nil;
          SharedRich := nil;
        end;
      end;
    finally
      X.Free;
    end;
  end;
  if not Done then
  begin
    D := Doc('xl/sharedStrings.xml', True);
    try
      N := D.DocumentElement.FirstChild;
      while N <> nil do
      begin
        if (N.NodeType = ELEMENT_NODE) and (XlLocal(N) = 'si') then
        begin
          if K >= Length(SharedStr) then
          begin
            SetLength(SharedStr, Max(64, K * 2));
            SetLength(SharedRich, Length(SharedStr));
          end;
          SharedStr[K] := DomSi(N, Rs);
          SharedRich[K] := Rs;
          Inc(K);
        end;
        N := N.NextSibling;
      end;
    finally
      D.Free;
    end;
  end;
  SetLength(SharedStr, K);
  SetLength(SharedRich, K);
end;

{ 表示形式の書式コードから、分類（画面の分類）を決める }
function XlCategoryOf(const ACode: string): TCsNumCategory;
var
  Secs: TCsSecs;
  I: Integer;
  HasY, HasD: Boolean;
  B: string;
begin
  if (ACode = '') or SameText(ACode, 'General') then begin Result := ncGeneral; Exit; end;
  if ACode = '@' then begin Result := ncText; Exit; end;
  Secs := CsSections(ACode);
  if (Length(Secs) > 0) and Secs[0].IsDate then
  begin
    B := LowerCase(Secs[0].Body);
    HasY := (Pos('y', B) > 0) or (Pos('d', B) > 0) or (Pos('g', B) > 0) or (Pos('m', B) > 0);
    HasD := (Pos('h', B) > 0) or (Pos('s', B) > 0);
    if HasD and not ((Pos('y', B) > 0) or (Pos('d', B) > 0) or (Pos('g', B) > 0)) then Result := ncTime else Result := ncDate;
    Exit;
  end;
  if Pos('%', ACode) > 0 then begin Result := ncPercent; Exit; end;
  if (Pos('¥', ACode) > 0) or (Pos('$', ACode) > 0) or (Pos('円', ACode) > 0) or (Pos('€', ACode) > 0) then begin Result := ncCurrency; Exit; end;
  Result := ncCustom;
  for I := 1 to Length(ACode) do
    if not (ACode[I] in ['0', '#', ',', '.', ';', '-', '(', ')']) then Exit;
  Result := ncNumber;
end;

procedure TXlReader.LoadStyles;
var
  D: TXMLDocument;
  Root, N, X, A, P: TDOMNode;
  Fonts: array of TXlFont;
  Fills: array of TXlFill;
  Borders: array of TXlBorder;
  I, J, FId, FlId, BId, NId, GradCnt, Unk: Integer;
  St: TCsStyle;
  S, Code, U: string;
  F: TXlFont;
  Fl: TXlFill;
  Bd: TXlBorder;

  function Side(AElem: TDOMNode): TCsBorder;
  var
    Nm: string;
    K: TCsLineStyle;
  begin
    Result.Style := lsNone;
    Result.Color := CsClBlack;
    if AElem = nil then Exit;
    Nm := XlAttr(AElem, 'style');
    for K := Low(TCsLineStyle) to High(TCsLineStyle) do
      if XlLineNames[K] = Nm then begin Result.Style := K; Break; end;
    Result.Color := Resolve(XlChild(AElem, 'color'), CsClBlack);
    if Result.Color = CsClDefault then Result.Color := CsClBlack;
  end;

begin
  SetLength(Styles, 1);
  Styles[0] := CsDefaultStyle;
  D := Doc('xl/styles.xml');
  if D = nil then Exit;
  try
    Root := D.DocumentElement;
    { 表示形式 }
    N := XlChild(Root, 'numFmts');
    if N <> nil then
    begin
      X := N.FirstChild;
      while X <> nil do
      begin
        if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'numFmt') then
          NumFmts.Values[XlAttr(X, 'numFmtId')] := XlAttr(X, 'formatCode');
        X := X.NextSibling;
      end;
    end;
    { フォント }
    N := XlChild(Root, 'fonts');
    X := nil;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'font') then
      begin
        F := Default(TXlFont);
        F.Color := CsClDefault;
        F.Size := 0;
        F.Name := XlAttr(XlChild(X, 'name'), 'val');
        F.Size := XlAttrFloat(XlChild(X, 'sz'), 'val', 0);
        F.B := (XlChild(X, 'b') <> nil) and XlAttrBool(XlChild(X, 'b'), 'val', True);
        F.I := (XlChild(X, 'i') <> nil) and XlAttrBool(XlChild(X, 'i'), 'val', True);
        F.Strike := (XlChild(X, 'strike') <> nil) and XlAttrBool(XlChild(X, 'strike'), 'val', True);
        A := XlChild(X, 'u');
        F.U := ulNone;
        if A <> nil then
        begin
          U := XlAttr(A, 'val', 'single');
          if U = 'double' then F.U := ulDouble
          else if U = 'singleAccounting' then F.U := ulSingleAccounting
          else if U = 'doubleAccounting' then F.U := ulDoubleAccounting
          else if U <> 'none' then F.U := ulSingle;
        end;
        U := XlAttr(XlChild(X, 'vertAlign'), 'val');
        if U = 'superscript' then F.Script := fvSuperscript else if U = 'subscript' then F.Script := fvSubscript else F.Script := fvNormal;
        A := XlChild(X, 'color');
        if A <> nil then
        begin
          F.Color := Resolve(TDOMElement(A), CsClDefault);
          { 文字の標準の色（テーマの 1＝dk1・auto）は、「シートの Font の色」にする }
          if (XlAttr(A, 'theme') = '1') and (XlAttr(A, 'tint') = '') then F.Color := CsClDefault;
        end;
        SetLength(Fonts, Length(Fonts) + 1);
        Fonts[High(Fonts)] := F;
      end;
      X := X.NextSibling;
    end;
    if Length(Fonts) > 0 then
    begin
      DefFontName := Fonts[0].Name;
      DefFontSize := Fonts[0].Size;
    end;
    { 塗りつぶし }
    N := XlChild(Root, 'fills');
    X := nil;
    GradCnt := 0;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'fill') then
      begin
        Fl := Default(TXlFill);
        Fl.None_ := True;
        Fl.Fg := CsClNone;
        Fl.Bg := CsClNone;
        P := XlChild(X, 'patternFill');
        if P <> nil then
        begin
          U := XlAttr(P, 'patternType', 'none');
          Fl.None_ := (U = 'none');
          Fl.Pattern := fpSolid;
          for J := Ord(Low(TCsFillPattern)) to Ord(High(TCsFillPattern)) do
            if XlPatternNames[TCsFillPattern(J)] = U then Fl.Pattern := TCsFillPattern(J);
          if not Fl.None_ then
          begin
            Fl.Fg := Resolve(XlChild(P, 'fgColor'), CsClBlack);
            Fl.Bg := Resolve(XlChild(P, 'bgColor'), CsClNone);
            if Fl.Fg = CsClDefault then Fl.Fg := CsClBlack;
            if Fl.Bg = CsClDefault then Fl.Bg := CsClNone;
            { 塗りつぶし solid は、前景色 }
          end;
        end
        else if XlChild(X, 'gradientFill') <> nil then
        begin
          Inc(GradCnt);
          Fl.None_ := False;
          Fl.Pattern := fpSolid;
          A := XlChild(XlChild(XlChild(X, 'gradientFill'), 'stop'), 'color');
          Fl.Fg := Resolve(TDOMElement(A), CsClWhite);
          if Fl.Fg = CsClDefault then Fl.Fg := CsClWhite;
        end;
        SetLength(Fills, Length(Fills) + 1);
        Fills[High(Fills)] := Fl;
      end;
      X := X.NextSibling;
    end;
    if GradCnt > 0 then Report.Add('', rsGradientFillReplacedByASolid, GradCnt);
    { 罫線 }
    N := XlChild(Root, 'borders');
    X := nil;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'border') then
      begin
        Bd := Default(TXlBorder);
        Bd.B[0] := Side(XlChild(X, 'left'));
        Bd.B[1] := Side(XlChild(X, 'top'));
        Bd.B[2] := Side(XlChild(X, 'right'));
        Bd.B[3] := Side(XlChild(X, 'bottom'));
        Bd.Diag := Side(XlChild(X, 'diagonal'));
        Bd.Up := XlAttrBool(X, 'diagonalUp', False);
        Bd.Down := XlAttrBool(X, 'diagonalDown', False);
        SetLength(Borders, Length(Borders) + 1);
        Borders[High(Borders)] := Bd;
      end;
      X := X.NextSibling;
    end;
    { セルの書式（cellXfs） }
    N := XlChild(Root, 'cellXfs');
    Unk := 0;
    SetLength(Styles, 0);
    X := nil;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'xf') then
      begin
        St := CsDefaultStyle;
        FId := XlAttrInt(X, 'fontId', 0);
        FlId := XlAttrInt(X, 'fillId', 0);
        BId := XlAttrInt(X, 'borderId', 0);
        NId := XlAttrInt(X, 'numFmtId', 0);
        if (FId >= 0) and (FId < Length(Fonts)) then
        begin
          F := Fonts[FId];
          if (F.Name <> '') and not SameText(F.Name, DefFontName) then St.FontName := F.Name;
          if (F.Size > 0) and (Abs(F.Size - DefFontSize) > 0.01) then St.FontSize := F.Size;
          St.Bold := F.B; St.Italic := F.I; St.Strike := F.Strike; St.Underline := F.U; St.FontScript := F.Script;
          St.FontColor := F.Color;
        end;
        if (FlId >= 0) and (FlId < Length(Fills)) and not Fills[FlId].None_ then
        begin
          St.FillColor := Fills[FlId].Fg;
          St.FillBack := Fills[FlId].Bg;
          St.FillPattern := Fills[FlId].Pattern;
          { gray125 などの模様は、塗りつぶしの色（前景）で表す }
        end;
        if (BId >= 0) and (BId < Length(Borders)) then
        begin
          Bd := Borders[BId];
          for J := 0 to 3 do St.Borders[J] := Bd.B[J];
          if (Bd.Diag.Style <> lsNone) and (Bd.Up or Bd.Down) then
          begin
            St.Diagonal := Bd.Diag; St.DiagUp := Bd.Up; St.DiagDown := Bd.Down;
          end;
        end;
        { 表示形式 }
        Code := NumFmts.Values[IntToStr(NId)];
        if Code = '' then Code := XlBuiltinCode(NId);
        if (Code = '') and (NId <> 0) then Inc(Unk);
        if SameText(Code, 'General') then Code := '';
        St.NumFormat := Code;
        St.NumCategory := XlCategoryOf(Code);
        { 配置・保護 }
        A := XlChild(X, 'alignment');
        if A <> nil then
        begin
          U := XlAttr(A, 'horizontal', 'general');
          for J := Ord(Low(TCsHAlign)) to Ord(High(TCsHAlign)) do if XlHAlignNames[TCsHAlign(J)] = U then St.HAlign := TCsHAlign(J);
          U := XlAttr(A, 'vertical', 'bottom');
          for J := Ord(Low(TCsVAlign)) to Ord(High(TCsVAlign)) do if XlVAlignNames[TCsVAlign(J)] = U then St.VAlign := TCsVAlign(J);
          St.Wrap := XlAttrBool(A, 'wrapText', False);
          St.Indent := EnsureRange(XlAttrInt(A, 'indent', 0), 0, 250);
          St.ShrinkToFit := XlAttrBool(A, 'shrinkToFit', False);
          St.Rotation := EnsureRange(XlAttrInt(A, 'textRotation', 0), 0, 255);
          St.ReadingOrder := EnsureRange(XlAttrInt(A, 'readingOrder', 0), 0, 2);
        end;
        A := XlChild(X, 'protection');
        if A <> nil then
        begin
          St.Unlocked := not XlAttrBool(A, 'locked', True);
          St.FormulaHidden := XlAttrBool(A, 'hidden', False);
        end;
        SetLength(Styles, Length(Styles) + 1);
        Styles[High(Styles)] := St;
      end;
      X := X.NextSibling;
    end;
    if Length(Styles) = 0 then begin SetLength(Styles, 1); Styles[0] := CsDefaultStyle; end;
    if Unk > 0 then Report.Add('', rsLocaleDependentBuiltInNumberFormat, Unk);
    { 段階 F5：条件付き書式の書式（文字と塗りつぶしだけ。塗りつぶしの色は bgColor） }
    N := XlChild(Root, 'dxfs');
    X := nil;
    if N <> nil then X := N.FirstChild;
    while X <> nil do
    begin
      if (X.NodeType = ELEMENT_NODE) and (XlLocal(X) = 'dxf') then
      begin
        SetLength(Dxfs, Length(Dxfs) + 1);
        Dxfs[High(Dxfs)] := LoadDxf(X);
      end;
      X := X.NextSibling;
    end;
  finally
    D.Free;
  end;
end;

function TXlReader.LoadDxf(AElem: TDOMNode): TCsStylePatch;
var
  F, A, P, C: TDOMNode;
  U: string;
begin
  Result := CsPatch([]);
  F := XlChild(AElem, 'font');
  if F <> nil then
  begin
    A := XlChild(F, 'b');
    if A <> nil then begin Include(Result.Fields, spBold); Result.Style.Bold := XlAttrBool(A, 'val', True); end;
    A := XlChild(F, 'i');
    if A <> nil then begin Include(Result.Fields, spItalic); Result.Style.Italic := XlAttrBool(A, 'val', True); end;
    A := XlChild(F, 'strike');
    if A <> nil then begin Include(Result.Fields, spStrike); Result.Style.Strike := XlAttrBool(A, 'val', True); end;
    A := XlChild(F, 'u');
    if A <> nil then
    begin
      Include(Result.Fields, spUnderline);
      U := XlAttr(A, 'val', 'single');
      if U = 'double' then Result.Style.Underline := ulDouble
      else if U = 'singleAccounting' then Result.Style.Underline := ulSingleAccounting
      else if U = 'doubleAccounting' then Result.Style.Underline := ulDoubleAccounting
      else if U = 'none' then Result.Style.Underline := ulNone
      else Result.Style.Underline := ulSingle;
    end;
    A := XlChild(F, 'color');
    if A <> nil then begin Include(Result.Fields, spFontColor); Result.Style.FontColor := Resolve(TDOMElement(A), CsClDefault); end;
  end;
  P := XlChild(XlChild(AElem, 'fill'), 'patternFill');
  if P <> nil then
  begin
    Include(Result.Fields, spFill);
    C := XlChild(P, 'bgColor');
    if C = nil then C := XlChild(P, 'fgColor');
    if (XlAttr(P, 'patternType') = 'none') or (C = nil) then Result.Style.FillColor := CsClNone
    else Result.Style.FillColor := Resolve(TDOMElement(C), CsClNone);
  end;
end;

{ 数のセルの、Raw（打つときの文字）：数は 15〜17 桁で戻る文字。日付は日付の文字、パーセントは % つき }
function XlRawOfNumber(ANum: Double; const AStyle: TCsStyle): string;
var
  Secs: TCsSecs;
  S: string;
  C: TCsColor;
begin
  Result := XlNum(ANum);
  if AStyle.NumFormat = '' then Exit;
  Secs := CsSections(AStyle.NumFormat);
  if (Length(Secs) > 0) and Secs[0].IsDate and (ANum >= 1) and (ANum < 2958466) then
  begin
    if Frac(ANum) = 0 then S := CsFormatValue(ANum, 'yyyy/m/d', C)
    else if AStyle.NumCategory = ncTime then S := CsFormatValue(ANum, 'h:mm:ss', C)
    else S := CsFormatValue(ANum, 'yyyy/m/d h:mm:ss', C);
    Result := S;
  end
  else if (Length(Secs) > 0) and Secs[0].IsDate and (ANum >= 0) and (ANum < 1) then
    Result := CsFormatValue(ANum, 'h:mm:ss', C)
  else if (AStyle.NumCategory = ncPercent) and (Pos('%', AStyle.NumFormat) > 0) then
    Result := XlNum(ANum * 100) + '%';
end;

{ 段階 P4：1 枚のシートの JSON を組む（XML の木で読むときも、順に読むときも、同じものを使う）。
  報告は、ためておき、Finish で、前と同じ順に出す（順に読むのに失敗して、木で読み直すとき、二重にしない） }
type
  TXlAnch = record
    R, C, NR, NC: Integer;
  end;
  TXlRootNote = record
    Item: string;
    Cnt: Integer;
  end;

  { 段階 F5：xlsx の cfRule 1 つ（属性と子の文字のまま。木で読む道・順に読む道が作り、TXlSB.AddCf が規則にする） }
  TXlCfRaw = record
    Sqref, Typ, Dxf, Prio, Op, Stop, Rank, Bottom, Percent, Above, EqAvg, StdDev, Text: string;
    F: array of string;                       // <formula> の並び
    CfvoT, CfvoV, CfvoGte: array of string;   // colorScale・dataBar・iconSet の <cfvo> の type・val・gte
    BarMin, BarMax, ShowVal, IconName, Rev: string;   // dataBar の minLength・maxLength、showValue、iconSet・reverse
    ColAuto, ColRgb, ColIdx, ColTheme, ColTint: array of string;   // colorScale の <color>
  end;

procedure XlCfAddF(var C: TXlCfRaw; const S: string);
begin
  SetLength(C.F, Length(C.F) + 1);
  C.F[High(C.F)] := S;
end;

procedure XlCfAddVo(var C: TXlCfRaw; const T, V: string; const G: string = '');
begin
  SetLength(C.CfvoT, Length(C.CfvoT) + 1);
  SetLength(C.CfvoV, Length(C.CfvoV) + 1);
  SetLength(C.CfvoGte, Length(C.CfvoGte) + 1);
  C.CfvoT[High(C.CfvoT)] := T;
  C.CfvoV[High(C.CfvoV)] := V;
  C.CfvoGte[High(C.CfvoGte)] := G;
end;

procedure XlCfAddCol(var C: TXlCfRaw; const AAuto, ARgb, AIdx, ATheme, ATint: string);
var
  N: Integer;
begin
  N := Length(C.ColRgb) + 1;
  SetLength(C.ColAuto, N); SetLength(C.ColRgb, N); SetLength(C.ColIdx, N); SetLength(C.ColTheme, N); SetLength(C.ColTint, N);
  C.ColAuto[N - 1] := AAuto; C.ColRgb[N - 1] := ARgb; C.ColIdx[N - 1] := AIdx; C.ColTheme[N - 1] := ATheme; C.ColTint[N - 1] := ATint;
end;

{ 木で読む道：cfRule の要素から }
function XlCfRawDom(AElem: TDOMNode; const ASqref: string): TXlCfRaw;
var
  N, M: TDOMNode;
begin
  Result := Default(TXlCfRaw);
  Result.Sqref := ASqref;
  Result.Typ := XlAttr(AElem, 'type'); Result.Dxf := XlAttr(AElem, 'dxfId'); Result.Prio := XlAttr(AElem, 'priority');
  Result.Op := XlAttr(AElem, 'operator'); Result.Stop := XlAttr(AElem, 'stopIfTrue'); Result.Rank := XlAttr(AElem, 'rank');
  Result.Bottom := XlAttr(AElem, 'bottom'); Result.Percent := XlAttr(AElem, 'percent'); Result.Above := XlAttr(AElem, 'aboveAverage');
  Result.EqAvg := XlAttr(AElem, 'equalAverage'); Result.StdDev := XlAttr(AElem, 'stdDev'); Result.Text := XlAttr(AElem, 'text');
  N := AElem.FirstChild;
  while N <> nil do
  begin
    if N.NodeType = ELEMENT_NODE then
      if XlLocal(N) = 'formula' then XlCfAddF(Result, XlNoWs(UTF16ToUTF8(N.TextContent)))
      else if (XlLocal(N) = 'colorScale') or (XlLocal(N) = 'dataBar') or (XlLocal(N) = 'iconSet') then
      begin
        if XlLocal(N) = 'dataBar' then
        begin
          Result.BarMin := XlAttr(N, 'minLength'); Result.BarMax := XlAttr(N, 'maxLength');
        end;
        if XlLocal(N) = 'iconSet' then
        begin
          Result.IconName := XlAttr(N, 'iconSet'); Result.Rev := XlAttr(N, 'reverse');
        end;
        Result.ShowVal := XlAttr(N, 'showValue');
        M := N.FirstChild;
        while M <> nil do
        begin
          if (M.NodeType = ELEMENT_NODE) and (XlLocal(M) = 'cfvo') then XlCfAddVo(Result, XlAttr(M, 'type'), XlAttr(M, 'val'), XlAttr(M, 'gte'))
          else if (M.NodeType = ELEMENT_NODE) and (XlLocal(M) = 'color') then
            XlCfAddCol(Result, XlAttr(M, 'auto'), XlAttr(M, 'rgb'), XlAttr(M, 'indexed'), XlAttr(M, 'theme'), XlAttr(M, 'tint'));
          M := M.NextSibling;
        end;
      end;
    N := N.NextSibling;
  end;
end;

type
  TXlSB = class
  private
    FR: TXlReader;
    FName: string;
    FDone: Boolean;
    CellsA, MergesA, StylesA, HidC, HidR, LinksA, RichA: TJSONArray;
    LinkBad: Integer;                               // 段階 F4：関係が見つからないハイパーリンク
    CfObj: array of TJSONObject;                    // 段階 F5：条件付き書式の規則（読んだ順）と優先
    CfPrio: array of Integer;
    CfBad: Integer;                                 // 持たない種類の規則
    CW, RH, CSt, RSt: TJSONObject;
    StyleMap: array of Integer;
    ColStyled: array of Boolean;
    MaxR, MaxC, DefW, DefH, FrR, FrC: Integer;
    ShowGrid, ShowHead, SplitPane, HasDrawing, HasLegacy, RowStyled: Boolean;
    R, C: Integer;                                  // 今の行・列
    Shared, SharedFail, ArrayCnt, RichCnt, NAnch, NRoots: Integer;
    Anch: array of TXlAnch;
    Roots: array of TXlRootNote;
    { 共有数式の親（si の番号ごと）：式の文字（= なし・_xlfn. なし）と、親のセル }
    SiText: array of string;
    SiC, SiR: array of Integer;
    Prot: TJSONObject;                              // 段階 F9：シートの保護（なければ nil）
    Page: TCsPageSetup;                             // 拡張 S1：印刷の設定
    HasPage, FitFlag: Boolean;                      // 印刷の設定を読んだ・sheetPr の fitToPage
    function StyleIdx(AXf: Integer): Integer;
    function SharedChild(const ASi: string; out AText: string): Boolean;
    procedure SharedParent(const ASi, AText: string);
  public
    constructor Create(AR: TXlReader; const AName: string);
    destructor Destroy; override;
    procedure SetView(const AGrid, AHead: string);
    procedure SetPane(const AState, AXSplit, AYSplit: string);
    procedure SetFormat(AHasW: Boolean; const AW: string; AHasH: Boolean; const AH: string);
    procedure AddCol(const AMin, AMax: string; AHasW: Boolean; const AW, AHidden: string; AHasSt: Boolean; const ASt: string);
    function BeginRow(const ARow, ACustH: string; AHasHt: Boolean; const AHt, AHidden, ACustF, AStyle: string): Boolean;
    procedure AddCell(const ARef, AStyle, AT: string; AHasCm, AHasF: Boolean; const AFx, AFt, AFRef, ASi: string; AHasV: Boolean;
      const AVal, AInline: string; ARich: Boolean);
    procedure AddMerge(const ARef: string);
    procedure AddLink(const ARef, ARid, ALoc: string);
    procedure AddCf(const ARaw: TXlCfRaw);
    procedure NoteRoot(const ALocal, ACount: string);
    procedure SetProtect(const APassword, ASheet, AHashValue: string; const AVals: array of string);
    { 拡張 S1：印刷の設定（printOptions・pageMargins・pageSetup・headerFooter・rowBreaks・colBreaks・sheetPr の fitToPage） }
    procedure SetPrintOpts(const AGrid, AHead, AHCen, AVCen: string);
    procedure SetMargins(const AL, AR, AT, AB, AH, AF: string);
    procedure SetPageAttrs(const APaper, AOrient, AScale, AFitW, AFitH, AOrder: string);
    procedure SetFitFlag(const AValue: string);
    procedure SetHeaderFooter(const AHead, AFoot: string);
    procedure AddBreak(AVert: Boolean; const AId: string);
    function Finish(ADefRows, ADefCols: Integer): TJSONObject;
  end;

constructor TXlSB.Create(AR: TXlReader; const AName: string);
var
  I: Integer;
begin
  inherited Create;
  FR := AR;
  FName := AName;
  StylesA := TJSONArray.Create;
  SetLength(StyleMap, Length(AR.Styles));
  for I := 0 to High(StyleMap) do StyleMap[I] := -1;
  StylesA.Add(TJSONData(CsStyleToJson(CsDefaultStyle)));          // 0 番：標準
  CellsA := TJSONArray.Create;
  MergesA := TJSONArray.Create;
  LinksA := TJSONArray.Create;
  RichA := TJSONArray.Create;
  HidC := TJSONArray.Create;
  HidR := TJSONArray.Create;
  CW := TJSONObject.Create; RH := TJSONObject.Create; CSt := TJSONObject.Create; RSt := TJSONObject.Create;
  DefW := 64; DefH := 20;
  ShowGrid := True; ShowHead := True;
  Page := CsDefaultPageSetup;                     // 拡張 S1
  SetLength(ColStyled, CsMaxCols);
  R := -1;
  C := -1;
end;

destructor TXlSB.Destroy;
var
  I: Integer;
begin
  if not FDone then
  begin
    CellsA.Free; MergesA.Free; StylesA.Free; HidC.Free; HidR.Free; LinksA.Free; RichA.Free;
    for I := 0 to High(CfObj) do CfObj[I].Free;
    CW.Free; RH.Free; CSt.Free; RSt.Free;
  end;
  Prot.Free;
  inherited Destroy;
end;

function TXlSB.StyleIdx(AXf: Integer): Integer;
var
  Js: TJSONObject;
begin
  if (AXf < 0) or (AXf >= Length(FR.Styles)) then AXf := 0;
  if StyleMap[AXf] < 0 then
  begin
    Js := CsStyleToJson(FR.Styles[AXf]);
    StylesA.Add(TJSONData(Js));
    StyleMap[AXf] := StylesA.Count - 1;
  end;
  Result := StyleMap[AXf];
end;

{ 目盛りの線（最初の sheetView） }
procedure TXlSB.SetView(const AGrid, AHead: string);
begin
  ShowGrid := XsBool(AGrid, True);
  ShowHead := XsBool(AHead, True);
end;

{ 固定（最初の sheetView の、最初の pane） }
procedure TXlSB.SetPane(const AState, AXSplit, AYSplit: string);
begin
  if (AState = 'frozen') or (AState = 'frozenSplit') then
  begin
    FrC := Max(0, XsInt(AXSplit, 0));
    FrR := Max(0, XsInt(AYSplit, 0));
  end
  else SplitPane := True;
end;

{ 既定の大きさ（sheetFormatPr） }
procedure TXlSB.SetFormat(AHasW: Boolean; const AW: string; AHasH: Boolean; const AH: string);
begin
  if AHasW then DefW := Max(1, Round(XsFloat(AW, 9.14) * 7))
  else DefW := 64;
  if AHasH then DefH := Max(1, Round(XsFloat(AH, 15) * 96 / 72));
end;

procedure TXlSB.AddCol(const AMin, AMax: string; AHasW: Boolean; const AW, AHidden: string; AHasSt: Boolean; const ASt: string);
var
  MinC, MaxCc, Cc: Integer;
begin
  MinC := XsInt(AMin, 1) - 1;
  MaxCc := XsInt(AMax, MinC + 1) - 1;
  if MaxCc > CsMaxCols - 1 then MaxCc := CsMaxCols - 1;
  if (MinC >= 0) and (MinC <= MaxCc) then
    for Cc := MinC to Min(MaxCc, MinC + 2000) do
    begin
      if AHasW then CW.Add(IntToStr(Cc), Max(0, Round(XsFloat(AW, 9.14) * 7)));
      if XsBool(AHidden, False) then HidC.Add(Cc);
      if AHasSt then
        if XsInt(ASt, 0) > 0 then
        begin
          CSt.Add(IntToStr(Cc), StyleIdx(XsInt(ASt, 0)));
          ColStyled[Cc] := True;
        end;
      MaxC := Max(MaxC, Cc);
    end;
end;

{ 行の始め。行がシートの外なら False（中のセルは読まない） }
function TXlSB.BeginRow(const ARow, ACustH: string; AHasHt: Boolean; const AHt, AHidden, ACustF, AStyle: string): Boolean;
begin
  R := XsInt(ARow, R + 2) - 1;
  Result := (R >= 0) and (R < CsMaxRows);
  if not Result then Exit;
  MaxR := Max(MaxR, R);
  if XsBool(ACustH, False) and AHasHt then
    RH.Add(IntToStr(R), Max(0, Round(XsFloat(AHt, 15) * 96 / 72)));
  if XsBool(AHidden, False) then HidR.Add(R);
  RowStyled := XsBool(ACustF, False) and (XsInt(AStyle, 0) > 0);
  if RowStyled then RSt.Add(IntToStr(R), StyleIdx(XsInt(AStyle, 0)));
  C := -1;
end;

const
  XlMaxSi = 1000000;     // 共有数式の si の番号の上限（これより大きいものは、展開しない）

{ 段階 F2：共有数式の親を覚える }
procedure TXlSB.SharedParent(const ASi, AText: string);
var
  K: Integer;
begin
  K := StrToIntDef(Trim(ASi), -1);
  if (K < 0) or (K > XlMaxSi) then Exit;
  if K >= Length(SiText) then
  begin
    SetLength(SiText, Max(K + 1, Length(SiText) * 2 + 8));
    SetLength(SiC, Length(SiText));
    SetLength(SiR, Length(SiText));
  end;
  SiText[K] := AText;
  SiC[K] := C;
  SiR[K] := R;
end;

{ 段階 F2：共有数式の子。親の式を、親からのずれだけ、相対参照をずらす（コピーと同じ）。親を知らなければ False }
function TXlSB.SharedChild(const ASi: string; out AText: string): Boolean;
var
  K: Integer;
  Ch: Boolean;
begin
  AText := '';
  K := StrToIntDef(Trim(ASi), -1);
  Result := (K >= 0) and (K < Length(SiText)) and (SiText[K] <> '');
  if not Result then Exit;
  { 解析は、= で始まる式の文字を受ける }
  AText := CsfTranslateFormula('=' + SiText[K], C - SiC[K], R - SiR[K], Ch);
  if (AText <> '') and (AText[1] = '=') then Delete(AText, 1, 1);
end;

{ 1 つのセル（c）。AT：t の属性（ないときは 'n'）。AHasF・AHasV：f・v の要素がある。AInline：t = inlineStr のときの is の文字。
  ASi：共有数式の番号 }
procedure TXlSB.AddCell(const ARef, AStyle, AT: string; AHasCm, AHasF: Boolean; const AFx, AFt, AFRef, ASi: string; AHasV: Boolean;
  const AVal, AInline: string; ARich: Boolean);
var
  I, Sid, CK, ArI, ArC1, ArR1, ArC2, ArR2: Integer;
  St: TCsStyle;
  Kd, Raw, Fx, CTxt, ArrRef: string;
  Num: Double;
  IsArr, ArOk: Boolean;
  Secs: TCsSecs;
  One: TJSONArray;
  Rr: TCsRichRuns;
begin
  if (ARef = '') or not XlSplitRef(ARef, C, I) then C := C + 1;
  if (C < 0) or (C >= CsMaxCols) then Exit;
  Sid := XsInt(AStyle, 0);
  if (Sid < 0) or (Sid >= Length(FR.Styles)) then Sid := 0;
  St := FR.Styles[Sid];
  Kd := 'e'; Raw := ''; Num := 0; CK := 0; CTxt := '';
  IsArr := False;
  ArrRef := '';
  if AT = 'inlineStr' then
  begin
    Raw := XlUnesc(AInline);
    if ARich then Inc(RichCnt);
    Kd := 't';
  end
  else if AHasF then
  begin
    { 数式：式の文字（= なし・_xlfn. なし）と、計算結果（キャッシュ） }
    Fx := '';
    if AFx <> '' then Fx := XlStripXlfn(XlUnesc(AFx));
    if AFt = 'shared' then
    begin
      { 段階 F2：親は覚える。子は、親の式をずらして作る。親を知らない子は、結果だけの値 }
      if Fx <> '' then
      begin
        Inc(Shared);
        SharedParent(ASi, Fx);
      end
      else if SharedChild(ASi, Fx) then Inc(Shared)
      else Inc(SharedFail);
    end
    else if AFt = 'array' then
    begin
      IsArr := True;
      ArrRef := AFRef;
    end;
    if Fx <> '' then
    begin
      Kd := 'f';
      Raw := '=' + Fx;
      { 動的配列の印も、配列の印もない式は、古い式：範囲を 1 つの値にする場所に、@ を補う }
      if not IsArr and not AHasCm then Raw := XlLegacyFix(Raw);
      if AHasV then
      begin
        if AT = 'str' then begin CK := Ord(ckText); CTxt := XlUnesc(AVal); end
        else if AT = 'b' then begin CK := Ord(ckBool); Num := Ord(AVal = '1'); end
        else if AT = 'e' then begin CK := Ord(ckError); CTxt := AVal; end
        else if AT = 's' then
        begin
          CK := Ord(ckText);
          I := StrToIntDef(AVal, -1);
          if (I >= 0) and (I <= High(FR.SharedStr)) then CTxt := FR.SharedStr[I];
        end
        else if CsTryFloat(AVal, Num) then
        begin
          CK := Ord(ckNumber);
          { 1904 年方式は、1900 年方式にする（結果の日付も。xls と同じ） }
          if FR.Date1904 then
          begin
            Secs := CsSections(St.NumFormat);
            if (St.NumFormat <> '') and (Length(Secs) > 0) and Secs[0].IsDate then Num := Num + 1462;
          end;
        end;
      end;
    end
    else
      { 展開できない共有数式：結果だけを値にする }
      if AHasV then
      begin
        if AT = 'str' then begin Kd := 't'; Raw := XlUnesc(AVal); end
        else if (AT = 'n') and CsTryFloat(AVal, Num) then begin Kd := 'n'; Raw := XlRawOfNumber(Num, St); end;
      end;
  end
  else if AHasV then
  begin
    if AT = 's' then
    begin
      I := StrToIntDef(AVal, -1);
      if (I >= 0) and (I <= High(FR.SharedStr)) then
      begin
        Kd := 't';
        { 数・式などに見える文字は ' を付ける（xls・ods と同じ。共有文字列ごとに 1 回だけ決める） }
        if I >= Length(FR.SharedRaw) then SetLength(FR.SharedRaw, Length(FR.SharedStr));
        if FR.SharedRaw[I] = '' then FR.SharedRaw[I] := #0 + OdTextRaw(FR.SharedStr[I]);
        Raw := System.Copy(FR.SharedRaw[I], 2, MaxInt);
        if (I <= High(FR.SharedRich)) and (FR.SharedRich[I] <> '') then              // 段階 F9：リッチテキスト
        begin
          One := TJSONArray.Create;
          Rr := CsRichSimplify(Raw, CsRichDecode(FR.SharedRich[I]), St, FR.DefFontName, FR.DefFontSize);
          if Length(Rr) > 0 then
          begin
            One := TJSONArray.Create;
            One.Add(R); One.Add(C); One.Add(CsRichToJson(Rr));
            RichA.Add(One);
          end;
        end;
      end;
    end
    else if (AT = 'str') or (AT = 'd') then begin Kd := 't'; Raw := XlUnesc(AVal); end
    else if AT = 'b' then begin Kd := 'b'; Num := Ord(AVal = '1'); if AVal = '1' then Raw := 'TRUE' else Raw := 'FALSE'; end
    else if AT = 'e' then begin Kd := 'x'; Raw := UpperCase(AVal); end
    else if CsTryFloat(AVal, Num) then
    begin
      Kd := 'n';
      { 1904 年方式は、1900 年方式にする }
      if FR.Date1904 then
      begin
        Secs := CsSections(St.NumFormat);
        if (St.NumFormat <> '') and (Length(Secs) > 0) and Secs[0].IsDate then Num := Num + 1462;
      end;
      Raw := XlRawOfNumber(Num, St);
    end;
  end;
  { 数・式などに見える文字・' で始まる文字は、文字として持つため、' を足す（共有文字列は、上で足した） }
  if (Kd = 't') and not ((AT = 's') and not AHasF) then Raw := OdTextRaw(Raw);
  { 内容も書式もないセルは、持たない }
  if (Kd = 'e') and (Sid = 0) and not ColStyled[C] and not RowStyled then Exit;
  One := TJSONArray.Create;
  One.Add(R); One.Add(C); One.Add(Raw); One.Add(StyleIdx(Sid)); One.Add(Kd);
  if (Kd = 'n') or (Kd = 'b') or (Kd = 'f') then
  begin
    One.Add(CsNumToStr(Num));
    if Kd = 'f' then
    begin
      One.Add(CK);
      One.Add(CTxt);
      if IsArr then
      begin
        { 配列の範囲（ref）：アンカーが、左上で、表の中に収まるとき、こぼれ出しの大きさにする }
        ArI := Pos(':', ArrRef);
        if ArI > 0 then
          ArOk := XlSplitRef(Copy(ArrRef, 1, ArI - 1), ArC1, ArR1) and XlSplitRef(Copy(ArrRef, ArI + 1, MaxInt), ArC2, ArR2)
        else
        begin
          ArOk := XlSplitRef(ArrRef, ArC1, ArR1);
          ArC2 := ArC1;
          ArR2 := ArR1;
        end;
        ArOk := ArOk and (ArC1 = C) and (ArR1 = R) and (ArC2 >= ArC1) and (ArR2 >= ArR1) and
          (ArC2 < CsMaxCols) and (ArR2 < CsMaxRows) and (Int64(ArC2 - ArC1 + 1) * (ArR2 - ArR1 + 1) <= CsfMaxArrCells);
        if not ArOk then Inc(ArrayCnt)
        else if ((ArC2 > ArC1) or (ArR2 > ArR1)) or not AHasCm then
        begin
          One.Add(ArR2 - ArR1 + 1);
          One.Add(ArC2 - ArC1 + 1);
          One.Add(Ord(not AHasCm));
          if (ArC2 > ArC1) or (ArR2 > ArR1) then
          begin
            if NAnch >= Length(Anch) then SetLength(Anch, NAnch * 2 + 8);
            Anch[NAnch].R := R; Anch[NAnch].C := C;
            Anch[NAnch].NR := ArR2 - ArR1 + 1; Anch[NAnch].NC := ArC2 - ArC1 + 1;
            Inc(NAnch);
          end;
        end;
      end;
    end;
  end;
  { TJSONData として足す：TJSONArray.Add(TJSONArray) は、同じものがないかを先頭から探す（セルの数の 2 乗の時間）。高速化 }
  CellsA.Add(TJSONData(One));
  MaxC := Max(MaxC, C);
end;

procedure TXlSB.AddMerge(const ARef: string);
var
  I, C1, R1, C2, R2: Integer;
  One: TJSONArray;
begin
  I := Pos(':', ARef);
  if (I > 0) and XlSplitRef(Copy(ARef, 1, I - 1), C1, R1) and XlSplitRef(Copy(ARef, I + 1, MaxInt), C2, R2) and
     (C2 < CsMaxCols) and (R2 < CsMaxRows) then
  begin
    One := TJSONArray.Create;
    One.Add(C1); One.Add(R1); One.Add(C2); One.Add(R2);
    MergesA.Add(TJSONData(One));
    MaxR := Max(MaxR, R2); MaxC := Max(MaxC, C2);
    { アンカー以外のセルの内容は、捨てる }
  end;
end;

{ 段階 F5：条件付き書式の規則 1 つ。sqref の範囲ごとに分け、式は、その範囲の左上から見た形に直す }
procedure TXlSB.AddCf(const ARaw: TXlCfRaw);
var
  K: TCsCondKind;
  Ru, Q: TCsCondRule;
  Parts: TStringDynArray;
  Rg, Base: TCsRange;
  I, J, Pr: Integer;
  S: string;
  Ok, First, Ch: Boolean;

  function Tr(const F: string): string;
  begin
    Result := F;
    if F = '' then Exit;
    Result := CsfTranslateFormula('=' + F, Rg.Col1 - Base.Col1, Rg.Row1 - Base.Row1, Ch);
    if (Result <> '') and (Result[1] = '=') then System.Delete(Result, 1, 1);
  end;

  function Bool(const S: string): Boolean;
  begin
    Result := (S = '1') or (LowerCase(S) = 'true');
  end;

begin
  Ok := True;
  S := ARaw.Typ;
  if S = 'cellIs' then K := cfCellIs
  else if S = 'expression' then K := cfExpression
  else if S = 'top10' then K := cfTop10
  else if S = 'aboveAverage' then K := cfAverage
  else if S = 'duplicateValues' then K := cfDuplicate
  else if S = 'uniqueValues' then K := cfUnique
  else if (S = 'containsText') or (S = 'notContainsText') or (S = 'beginsWith') or (S = 'endsWith') then K := cfText
  else if S = 'containsBlanks' then K := cfBlanks
  else if S = 'notContainsBlanks' then K := cfNoBlanks
  else if S = 'containsErrors' then K := cfErrors
  else if S = 'notContainsErrors' then K := cfNoErrors
  else if S = 'colorScale' then K := cfColorScale
  else if S = 'dataBar' then K := cfDataBar
  else if S = 'iconSet' then K := cfIconSet
  else begin K := cfCellIs; Ok := False; end;
  if Ok and (K = cfAverage) and (ARaw.StdDev <> '') then Ok := False;
  Ru := CsCondRule(K, CsRange(0, 0, 0, 0));
  if Ok then
    case K of
      cfCellIs:
        begin
          Ok := False;
          for J := 0 to Ord(coLessEqual) do
            if CsCondOpNames[TCsCondOp(J)] = ARaw.Op then begin Ru.Op := TCsCondOp(J); Ok := True; end;
          if Length(ARaw.F) > 0 then Ru.F1 := ARaw.F[0] else Ok := False;
          if Ru.Op in [coBetween, coNotBetween] then
            if Length(ARaw.F) > 1 then Ru.F2 := ARaw.F[1] else Ok := False;
        end;
      cfExpression: if Length(ARaw.F) > 0 then Ru.F1 := ARaw.F[0] else Ok := False;
      cfTop10:
        begin
          Ru.Rank := StrToIntDef(ARaw.Rank, 10);
          Ru.Bottom := Bool(ARaw.Bottom);
          Ru.Percent := Bool(ARaw.Percent);
        end;
      cfAverage:
        begin
          Ru.Below := (ARaw.Above = '0') or (LowerCase(ARaw.Above) = 'false');
          Ru.EqualAvg := Bool(ARaw.EqAvg);
        end;
      cfText:
        begin
          if S = 'notContainsText' then Ru.Op := coNotContains
          else if S = 'beginsWith' then Ru.Op := coBeginsWith
          else if S = 'endsWith' then Ru.Op := coEndsWith
          else Ru.Op := coContains;
          Ru.Text := ARaw.Text;
        end;
      cfColorScale:
        begin
          Ru.ScaleN := Min(Length(ARaw.CfvoT), 3);
          if (Ru.ScaleN < 2) or (Length(ARaw.ColRgb) < Ru.ScaleN) then Ok := False;
          for J := 0 to Ru.ScaleN - 1 do
          begin
            S := ARaw.CfvoT[J];
            if S = 'min' then Ru.Scale[J].Kind := skMin
            else if S = 'max' then Ru.Scale[J].Kind := skMax
            else if S = 'num' then Ru.Scale[J].Kind := skNum
            else if S = 'percent' then Ru.Scale[J].Kind := skPercent
            else if S = 'percentile' then Ru.Scale[J].Kind := skPercentile
            else Ok := False;
            Ru.Scale[J].Value := StrToFloatDef(ARaw.CfvoV[J], 0, CsFS);
            if J < Length(ARaw.ColRgb) then
              Ru.Scale[J].Color := FR.ResolveA(ARaw.ColAuto[J], ARaw.ColRgb[J], ARaw.ColIdx[J], ARaw.ColTheme[J], ARaw.ColTint[J], CsClBlack);
          end;
        end;
      cfDataBar, cfIconSet:
        begin
          if K = cfIconSet then
          begin
            Ok := False;
            if ARaw.IconName = '' then begin CsSetIcons(Ru, is3TrafficLights1); Ok := True; end
            else
              for J := 0 to Ord(High(TCsIconSet)) do
                if CsIconSetNames[TCsIconSet(J)] = ARaw.IconName then begin CsSetIcons(Ru, TCsIconSet(J)); Ok := True; end;
            Ru.Reverse := Bool(ARaw.Rev);
            if Ok and (Length(ARaw.CfvoT) <> Ru.ScaleN) then Ok := False;
          end
          else
          begin
            Ru.BarMinLen := StrToIntDef(ARaw.BarMin, 10);
            Ru.BarMaxLen := StrToIntDef(ARaw.BarMax, 90);
            if Length(ARaw.ColRgb) > 0 then
              Ru.BarColor := FR.ResolveA(ARaw.ColAuto[0], ARaw.ColRgb[0], ARaw.ColIdx[0], ARaw.ColTheme[0], ARaw.ColTint[0], Ru.BarColor);
            if Length(ARaw.CfvoT) <> 2 then Ok := False;
          end;
          Ru.HideValue := (ARaw.ShowVal = '0') or (LowerCase(ARaw.ShowVal) = 'false');
          if Ok then
            for J := 0 to Ru.ScaleN - 1 do
            begin
              S := ARaw.CfvoT[J];
              if S = 'min' then Ru.Scale[J].Kind := skMin
              else if S = 'max' then Ru.Scale[J].Kind := skMax
              else if S = 'num' then Ru.Scale[J].Kind := skNum
              else if S = 'percent' then Ru.Scale[J].Kind := skPercent
              else if S = 'percentile' then Ru.Scale[J].Kind := skPercentile
              else Ok := False;
              Ru.Scale[J].Value := StrToFloatDef(ARaw.CfvoV[J], 0, CsFS);
              Ru.Scale[J].Gt := (ARaw.CfvoGte[J] = '0') or (LowerCase(ARaw.CfvoGte[J]) = 'false');
            end;
        end;
    end;
  if not Ok then begin Inc(CfBad); Exit; end;
  Ru.StopIfTrue := Bool(ARaw.Stop);
  I := StrToIntDef(ARaw.Dxf, -1);
  if not (K in [cfColorScale, cfDataBar, cfIconSet]) and (I >= 0) and (I <= High(FR.Dxfs)) then Ru.Format := FR.Dxfs[I];
  Pr := StrToIntDef(ARaw.Prio, MaxInt);
  Parts := SplitString(ARaw.Sqref, ' ');
  First := True;
  for J := 0 to High(Parts) do
  begin
    if Parts[J] = '' then Continue;
    if not CsRangeFromText(StringReplace(Parts[J], '$', '', [rfReplaceAll]), Rg) then Continue;
    if First then begin Base := Rg; First := False; end;
    Q := Ru;
    Q.Range := Rg;
    Q.F1 := Tr(Ru.F1);
    Q.F2 := Tr(Ru.F2);
    SetLength(CfObj, Length(CfObj) + 1);
    SetLength(CfPrio, Length(CfPrio) + 1);
    CfObj[High(CfObj)] := CsCondToJson(Q);
    CfPrio[High(CfPrio)] := Pr;
  end;
end;

{ 段階 F4：ハイパーリンク 1 つ（ref は範囲でもよい。1 万セルまで） }
procedure TXlSB.AddLink(const ARef, ARid, ALoc: string);
var
  I, C1, R1, C2, R2, CC, RR, N: Integer;
  T: string;
  One: TJSONArray;
begin
  T := '';
  if ARid <> '' then
  begin
    I := FR.LinkRels.IndexOfName(ARid);
    if I < 0 then begin Inc(LinkBad); Exit; end;
    T := FR.LinkRels.ValueFromIndex[I];
    if ALoc <> '' then T := T + '#' + ALoc;
  end
  else if ALoc <> '' then T := '#' + ALoc
  else Exit;
  I := Pos(':', ARef);
  if I > 0 then
  begin
    if not (XlSplitRef(Copy(ARef, 1, I - 1), C1, R1) and XlSplitRef(Copy(ARef, I + 1, MaxInt), C2, R2)) then Exit;
  end
  else
  begin
    if not XlSplitRef(ARef, C1, R1) then Exit;
    C2 := C1;
    R2 := R1;
  end;
  C2 := Min(C2, CsMaxCols - 1);
  R2 := Min(R2, CsMaxRows - 1);
  N := 0;
  for RR := R1 to R2 do
    for CC := C1 to C2 do
    begin
      if N >= 10000 then Exit;
      Inc(N);
      One := TJSONArray.Create;
      One.Add(RR); One.Add(CC); One.Add(T);
      LinksA.Add(TJSONData(One));
      MaxR := Max(MaxR, RR); MaxC := Max(MaxC, CC);
    end;
end;

{ 根の子の要素（持てないものの報告）。ACount：count の属性 }
{ 段階 F9：シートの保護（sheetProtection）。AVals は CsProtectNames の順の属性。sheet が 1 でなければ、保護しない。
  新しい形のハッシュ（hashValue：SHA-512 など）は持てない（パスワードなしの保護にして、報告する） }
procedure TXlSB.SetProtect(const APassword, ASheet, AHashValue: string; const AVals: array of string);
var
  Po: TCsProtectOption;
  A: TJSONArray;
  V: string;
begin
  if not ((ASheet = '1') or SameText(ASheet, 'true')) then Exit;
  FreeAndNil(Prot);
  Prot := TJSONObject.Create;
  if APassword <> '' then Prot.Add('hash', UpperCase(APassword));
  A := TJSONArray.Create;
  for Po := Low(TCsProtectOption) to High(TCsProtectOption) do
  begin
    V := AVals[Ord(Po)];
    if Po in [poSelectLocked, poSelectUnlocked] then
    begin
      if not ((V = '1') or SameText(V, 'true')) then A.Add(CsProtectNames[Po]);
    end
    else if (V = '0') or SameText(V, 'false') then A.Add(CsProtectNames[Po]);
  end;
  Prot.Add('allow', A);
  if (APassword = '') and (AHashValue <> '') then
  begin
    if NRoots >= Length(Roots) then SetLength(Roots, NRoots * 2 + 4);
    Roots[NRoots].Item := rsSheetProtectionPasswordNewFormat;
    Roots[NRoots].Cnt := 1;
    Inc(NRoots);
  end;
end;

{ ---- 拡張 S1：印刷の設定 ---- }

function XlBool(const S: string): Boolean;
begin
  Result := (S = '1') or SameText(S, 'true');
end;

function XlInchToCm(const S: string; ADef: Double): Double;
var
  V: Double;
begin
  if TryStrToFloat(S, V, CsFS) and (V >= 0) then Result := V * 2.54 else Result := ADef;
end;

{ ヘッダー・フッターの文字（&L…&C…&R…）を、左・中・右に分ける。&& は & のまま残す }
procedure XlSplitHF(const S: string; out AL, AC, AR: string);
var
  I, Part: Integer;
  Ch: Char;
begin
  AL := ''; AC := ''; AR := '';
  Part := 1;                         // 区切りがないときは中央（Excel と同じ）
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '&') and (I < Length(S)) then
    begin
      Ch := UpCase(S[I + 1]);
      if (Ch = 'L') or (Ch = 'C') or (Ch = 'R') then
      begin
        if Ch = 'L' then Part := 0 else if Ch = 'C' then Part := 1 else Part := 2;
        Inc(I, 2);
        Continue;
      end;
      { ほかの印（&P・&& など）は 2 文字のまま写す }
      case Part of 0: AL := AL + Copy(S, I, 2); 1: AC := AC + Copy(S, I, 2); else AR := AR + Copy(S, I, 2); end;
      Inc(I, 2);
      Continue;
    end;
    case Part of 0: AL := AL + S[I]; 1: AC := AC + S[I]; else AR := AR + S[I]; end;
    Inc(I);
  end;
end;

procedure TXlSB.SetPrintOpts(const AGrid, AHead, AHCen, AVCen: string);
begin
  HasPage := True;
  Page.PrintGrid := XlBool(AGrid);
  Page.PrintHeadings := XlBool(AHead);
  Page.CenterH := XlBool(AHCen);
  Page.CenterV := XlBool(AVCen);
end;

procedure TXlSB.SetMargins(const AL, AR, AT, AB, AH, AF: string);
begin
  HasPage := True;
  Page.MarginLeft := XlInchToCm(AL, Page.MarginLeft);
  Page.MarginRight := XlInchToCm(AR, Page.MarginRight);
  Page.MarginTop := XlInchToCm(AT, Page.MarginTop);
  Page.MarginBottom := XlInchToCm(AB, Page.MarginBottom);
  Page.MarginHeader := XlInchToCm(AH, Page.MarginHeader);
  Page.MarginFooter := XlInchToCm(AF, Page.MarginFooter);
end;

procedure TXlSB.SetPageAttrs(const APaper, AOrient, AScale, AFitW, AFitH, AOrder: string);
begin
  HasPage := True;
  case XsInt(APaper, 9) of
    8: Page.Paper := psA3;
    11: Page.Paper := psA5;
    12: Page.Paper := psB4;
    13: Page.Paper := psB5;
    1: Page.Paper := psLetter;
    5: Page.Paper := psLegal;
  else
    Page.Paper := psA4;
  end;
  Page.Landscape := AOrient = 'landscape';
  Page.Scale := EnsureRange(XsInt(AScale, 100), 10, 400);
  Page.FitWide := Max(0, XsInt(AFitW, 1));      // 属性がなければ 1（Excel の既定）。fitToPage のときだけ使う
  Page.FitTall := Max(0, XsInt(AFitH, 1));
  Page.OverThenDown := AOrder = 'overThenDown';
end;

procedure TXlSB.SetFitFlag(const AValue: string);
begin
  FitFlag := XlBool(AValue);
end;

procedure TXlSB.SetHeaderFooter(const AHead, AFoot: string);
begin
  HasPage := True;
  XlSplitHF(AHead, Page.HeaderLeft, Page.HeaderCenter, Page.HeaderRight);
  XlSplitHF(AFoot, Page.FooterLeft, Page.FooterCenter, Page.FooterRight);
end;

procedure TXlSB.AddBreak(AVert: Boolean; const AId: string);
var
  V: Integer;
begin
  V := XsInt(AId, -1);
  if V <= 0 then Exit;
  HasPage := True;
  if AVert then
  begin
    SetLength(Page.RowBreaks, Length(Page.RowBreaks) + 1);
    Page.RowBreaks[High(Page.RowBreaks)] := V;
  end
  else
  begin
    SetLength(Page.ColBreaks, Length(Page.ColBreaks) + 1);
    Page.ColBreaks[High(Page.ColBreaks)] := V;
  end;
end;

procedure TXlSB.NoteRoot(const ALocal, ACount: string);
var
  It: string;
  N: Integer;
begin
  N := 1;
  if ALocal = 'drawing' then begin HasDrawing := True; Exit; end
  else if ALocal = 'legacyDrawing' then begin HasLegacy := True; Exit; end
  else if ALocal = 'dataValidations' then begin It := rsDataValidation; N := XsInt(ACount, 1); end
  else if ALocal = 'tableParts' then begin It := rsTables; N := XsInt(ACount, 1); end
  else if ALocal = 'autoFilter' then It := rsFilters
  else Exit;
  if NRoots >= Length(Roots) then SetLength(Roots, NRoots * 2 + 4);
  Roots[NRoots].Item := It;
  Roots[NRoots].Cnt := N;
  Inc(NRoots);
end;

function TXlSB.Finish(ADefRows, ADefCols: Integer): TJSONObject;
var
  I, ArI, RR, CC: Integer;
  MpC: specialize TDictionary<Int64, TJSONArray>;
  One: TJSONArray;
  O, O2: TJSONObject;
begin
  { 報告（前と同じ順） }
  if SplitPane then FR.Report.Add(FName, rsSplitPanesNotFrozen, 1);
  if RichCnt > 0 then FR.Report.Add(FName, rsRichTextFormattingPartial, RichCnt);
  if HasDrawing and not FR.DrawFound then FR.Report.Add(FName, rsPicturesChartsAndShapes, 1);
  if HasLegacy and not FR.CmtFound then FR.Report.Add(FName, rsComments, 1);
  for I := 0 to NRoots - 1 do FR.Report.Add(FName, Roots[I].Item, Roots[I].Cnt);
  if SharedFail > 0 then FR.Report.Add(FName, rsSharedFormulasThatCouldNotBe, SharedFail);
  if LinkBad > 0 then FR.Report.Add(FName, rsHyperlinksUnknownTarget, LinkBad);
  if CfBad > 0 then FR.Report.Add(FName, rsConditionalFormattingSomeTypes, CfBad);
  if ArrayCnt > 0 then FR.Report.Add(FName, rsArrayFormulasWithAnInvalidRange, ArrayCnt);
  { 配列の範囲の中の、アンカー以外のセル（ファイルの結果）に、子の印（@アンカー）を付ける }
  if NAnch > 0 then
  begin
    MpC := specialize TDictionary<Int64, TJSONArray>.Create;
    try
      for I := 0 to CellsA.Count - 1 do
      begin
        One := CellsA.Arrays[I];
        MpC.AddOrSetValue(Int64(One.Integers[0]) * CsMaxCols + One.Integers[1], One);
      end;
      for ArI := 0 to NAnch - 1 do
        for RR := Anch[ArI].R to Anch[ArI].R + Anch[ArI].NR - 1 do
          for CC := Anch[ArI].C to Anch[ArI].C + Anch[ArI].NC - 1 do
            if ((RR <> Anch[ArI].R) or (CC <> Anch[ArI].C)) and MpC.TryGetValue(Int64(RR) * CsMaxCols + CC, One) then
              if (One.Strings[4] <> 'f') and (One.Strings[4] <> 'e') then
                One.Add('@' + XlCellRef(Anch[ArI].C, Anch[ArI].R));
    finally
      MpC.Free;
    end;
  end;
  { まとめる }
  O := TJSONObject.Create;
  O.Add('showGridLines', ShowGrid);
  O.Add('showHeaders', ShowHead);
  O.Add('rows', Max(ADefRows, Min(CsMaxRows, MaxR + 1)));
  O.Add('cols', Max(ADefCols, Min(CsMaxCols, MaxC + 1)));
  O.Add('frozenRows', Min(FrR, Max(ADefRows, MaxR + 1) - 1));
  O.Add('frozenCols', Min(FrC, Max(ADefCols, MaxC + 1) - 1));
  if Prot <> nil then begin O.Add('protect', Prot); Prot := nil; end;
  O.Add('defaultColWidth', DefW);
  O.Add('defaultRowHeight', DefH);
  FDone := True;                                    // ここから、配列・オブジェクトの持ち主は O
  O.Add('colWidths', CW);
  O.Add('rowHeights', RH);
  O.Add('hiddenCols', HidC);
  O.Add('hiddenRows', HidR);
  O.Add('sheetStyle', 0);
  O.Add('colStyles', CSt);
  O.Add('rowStyles', RSt);
  O.Add('styles', StylesA);
  O.Add('cells', CellsA);
  O.Add('merges', MergesA);
  if LinksA.Count > 0 then O.Add('links', LinksA) else LinksA.Free;
  LinksA := nil;
  if RichA.Count > 0 then O.Add('rich', RichA) else RichA.Free;
  RichA := nil;
  { 段階 F5：条件付き書式（優先の順。同じ優先は、読んだ順） }
  if Length(CfObj) > 0 then
  begin
    for I := 1 to High(CfObj) do
    begin
      ArI := I;
      while (ArI > 0) and (CfPrio[ArI - 1] > CfPrio[ArI]) do
      begin
        RR := CfPrio[ArI]; CfPrio[ArI] := CfPrio[ArI - 1]; CfPrio[ArI - 1] := RR;
        O2 := CfObj[ArI]; CfObj[ArI] := CfObj[ArI - 1]; CfObj[ArI - 1] := O2;
        Dec(ArI);
      end;
    end;
    One := TJSONArray.Create;
    for I := 0 to High(CfObj) do One.Add(CfObj[I]);
    CfObj := nil;
    O.Add('condFormats', One);
  end;
  { 拡張 S1：印刷の設定（ページに合わせるは、sheetPr の fitToPage があるときだけ） }
  if HasPage then
  begin
    if not FitFlag then begin Page.FitWide := 0; Page.FitTall := 0; end;
    if not CsIsDefaultPageSetup(Page) then O.Add('pageSetup', CsPageSetupToJson(Page));
  end;
  Result := O;
end;

{ 1 枚のシートの XML を、XML の木（DOM）で読んで、独自の形式の JSON（TJSONObject）にする }
function XlSheetToJsonDom(AR: TXlReader; const APath, AName: string; ADefRows, ADefCols: Integer): TJSONObject;
var
  D: TXMLDocument;
  Root, N, Row, Cn, F, V, Pn: TDOMNode;
  B: TXlSB;
  T, Fx, Val, Inl: string;
  Rich: Boolean;
  Po: TCsProtectOption;
  PV: array[TCsProtectOption] of string;
  Sq: string;                                       // 拡張 S1
  Hz: Boolean;
begin
  D := AR.Doc(APath, True);                       // 文字の空白を残す（式などは XlNoWs で、前と同じに）
  if D = nil then raise ECsFormat.Create(APath + rsIsMissing2);
  B := TXlSB.Create(AR, AName);
  try
    Root := D.DocumentElement;
    { 目盛りの線・固定 }
    N := XlChild(XlChild(Root, 'sheetViews'), 'sheetView');
    if N <> nil then B.SetView(XlAttr(N, 'showGridLines'), XlAttr(N, 'showRowColHeaders'));
    Pn := XlChild(N, 'pane');
    if Pn <> nil then B.SetPane(XlAttr(Pn, 'state'), XlAttr(Pn, 'xSplit'), XlAttr(Pn, 'ySplit'));
    { 既定の大きさ }
    N := XlChild(Root, 'sheetFormatPr');
    if N <> nil then
      B.SetFormat(XlHas(N, 'defaultColWidth'), XlAttr(N, 'defaultColWidth'), XlHas(N, 'defaultRowHeight'), XlAttr(N, 'defaultRowHeight'));
    { 列 }
    N := XlChild(Root, 'cols');
    if N <> nil then
    begin
      Cn := N.FirstChild;
      while Cn <> nil do
      begin
        if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'col') then
          B.AddCol(XlAttr(Cn, 'min'), XlAttr(Cn, 'max'), XlHas(Cn, 'width'), XlAttr(Cn, 'width'), XlAttr(Cn, 'hidden'),
            XlHas(Cn, 'style'), XlAttr(Cn, 'style'));
        Cn := Cn.NextSibling;
      end;
    end;
    { セル }
    N := XlChild(Root, 'sheetData');
    Row := nil;
    if N <> nil then Row := N.FirstChild;
    while Row <> nil do
    begin
      if (Row.NodeType = ELEMENT_NODE) and (XlLocal(Row) = 'row') and
         B.BeginRow(XlAttr(Row, 'r'), XlAttr(Row, 'customHeight'), XlHas(Row, 'ht'), XlAttr(Row, 'ht'), XlAttr(Row, 'hidden'),
           XlAttr(Row, 'customFormat'), XlAttr(Row, 's')) then
      begin
        Cn := Row.FirstChild;
        while Cn <> nil do
        begin
          if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'c') then
          begin
            T := XlAttr(Cn, 't', 'n');
            F := XlChild(Cn, 'f');
            V := XlChild(Cn, 'v');
            Fx := '';
            if F <> nil then Fx := XlNoWs(UTF16ToUTF8(F.TextContent));
            Val := '';
            if V <> nil then
            begin
              Val := UTF16ToUTF8(V.TextContent);
              if T <> 'str' then Val := XlNoWs(Val);
            end;
            Rich := False;
            Inl := '';
            if T = 'inlineStr' then Inl := XlText(XlChild(Cn, 'is'), Rich);
            B.AddCell(XlAttr(Cn, 'r'), XlAttr(Cn, 's'), T, XlAttr(Cn, 'cm') <> '', F <> nil, Fx, XlAttr(F, 't'), XlAttr(F, 'ref'),
              XlAttr(F, 'si'), V <> nil, Val, Inl, Rich);
          end;
          Cn := Cn.NextSibling;
        end;
      end;
      Row := Row.NextSibling;
    end;
    { 結合 }
    N := XlChild(Root, 'mergeCells');
    if N <> nil then
    begin
      Cn := N.FirstChild;
      while Cn <> nil do
      begin
        if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'mergeCell') then B.AddMerge(XlAttr(Cn, 'ref'));
        Cn := Cn.NextSibling;
      end;
    end;
    { シートの保護（段階 F9） }
    N := XlChild(Root, 'sheetProtection');
    if N <> nil then
    begin
      for Po := Low(TCsProtectOption) to High(TCsProtectOption) do PV[Po] := XlAttr(N, CsProtectNames[Po]);
      B.SetProtect(XlAttr(N, 'password'), XlAttr(N, 'sheet'), XlAttr(N, 'hashValue'), PV);
    end;
    { ハイパーリンク（段階 F4） }
    N := XlChild(Root, 'hyperlinks');
    if N <> nil then
    begin
      Cn := N.FirstChild;
      while Cn <> nil do
      begin
        if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'hyperlink') then
          B.AddLink(XlAttr(Cn, 'ref'), XlAttrLocal(Cn, 'id'), XlAttr(Cn, 'location'));
        Cn := Cn.NextSibling;
      end;
    end;
    { 条件付き書式（段階 F5） }
    N := Root.FirstChild;
    while N <> nil do
    begin
      if (N.NodeType = ELEMENT_NODE) and (XlLocal(N) = 'conditionalFormatting') then
      begin
        Cn := N.FirstChild;
        while Cn <> nil do
        begin
          if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'cfRule') then B.AddCf(XlCfRawDom(Cn, XlAttr(N, 'sqref')));
          Cn := Cn.NextSibling;
        end;
      end;
      N := N.NextSibling;
    end;
    { 拡張 S1：印刷の設定 }
    B.SetFitFlag(XlAttr(XlChild(XlChild(Root, 'sheetPr'), 'pageSetUpPr'), 'fitToPage'));
    N := XlChild(Root, 'printOptions');
    if N <> nil then B.SetPrintOpts(XlAttr(N, 'gridLines'), XlAttr(N, 'headings'), XlAttr(N, 'horizontalCentered'), XlAttr(N, 'verticalCentered'));
    N := XlChild(Root, 'pageMargins');
    if N <> nil then
      B.SetMargins(XlAttr(N, 'left'), XlAttr(N, 'right'), XlAttr(N, 'top'), XlAttr(N, 'bottom'), XlAttr(N, 'header'), XlAttr(N, 'footer'));
    N := XlChild(Root, 'pageSetup');
    if N <> nil then
      B.SetPageAttrs(XlAttr(N, 'paperSize'), XlAttr(N, 'orientation'), XlAttr(N, 'scale'), XlAttr(N, 'fitToWidth'),
        XlAttr(N, 'fitToHeight'), XlAttr(N, 'pageOrder'));
    N := XlChild(Root, 'headerFooter');
    if N <> nil then
    begin
      Cn := XlChild(N, 'oddHeader');
      Sq := '';
      if Cn <> nil then Sq := UTF16ToUTF8(Cn.TextContent);
      Cn := XlChild(N, 'oddFooter');
      if Cn <> nil then B.SetHeaderFooter(Sq, UTF16ToUTF8(Cn.TextContent)) else B.SetHeaderFooter(Sq, '');
    end;
    for Hz in [True, False] do
    begin
      if Hz then N := XlChild(Root, 'rowBreaks') else N := XlChild(Root, 'colBreaks');
      if N = nil then Continue;
      Cn := N.FirstChild;
      while Cn <> nil do
      begin
        if (Cn.NodeType = ELEMENT_NODE) and (XlLocal(Cn) = 'brk') then B.AddBreak(Hz, XlAttr(Cn, 'id'));
        Cn := Cn.NextSibling;
      end;
    end;
    { 持てないもの }
    N := Root.FirstChild;
    while N <> nil do
    begin
      if N.NodeType = ELEMENT_NODE then B.NoteRoot(XlLocal(N), XlAttr(N, 'count'));
      N := N.NextSibling;
    end;
    Result := B.Finish(ADefRows, ADefCols);
  finally
    B.Free;
    D.Free;
  end;
end;

{ 段階 P4：1 つのセル（今の開始タグが c） }
procedure XlPullCell(X: TXlPull; B: TXlSB);
var
  Ref, S, T, Fx, Ft, FRef, Si, Val, Inl: string;
  HasCm, HasF, HasV, HasIs, Rich: Boolean;
begin
  Ref := X.Attr('r');
  S := X.Attr('s');
  T := X.Attr('t', 'n');
  HasCm := X.Attr('cm') <> '';
  HasF := False; HasV := False; HasIs := False; Rich := False;
  Fx := ''; Ft := ''; FRef := ''; Si := ''; Val := ''; Inl := '';
  while X.NextChild do
    if not HasF and X.IsName('f') then
    begin
      HasF := True;
      Ft := X.Attr('t');
      FRef := X.Attr('ref');
      Si := X.Attr('si');
      Fx := X.ReadText;
    end
    else if not HasV and X.IsName('v') then
    begin
      HasV := True;
      if T = 'str' then Val := X.ReadTextWs else Val := X.ReadText;
    end
    else if not HasIs and (T = 'inlineStr') and X.IsName('is') then
    begin
      HasIs := True;
      Inl := PullXlText(X, Rich);
    end
    else X.Skip;
  B.AddCell(Ref, S, T, HasCm, HasF, Fx, Ft, FRef, Si, HasV, Val, Inl, Rich);
end;

{ 段階 P4：1 枚のシートの XML を、木を作らずに、前から順に読む（XlSheetToJsonDom と同じ JSON・報告）。
  読めない形は EXlPull（報告は、まだ出していない） }
function XlSheetToJsonPull(AR: TXlReader; ABuf: PChar; ALen: Integer; const AName: string; ADefRows, ADefCols: Integer): TJSONObject;
var
  X: TXlPull;
  B: TXlSB;
  L: string;
  SeenView, SeenSv, SeenPane, SeenFmt, SeenCols, SeenData, SeenMerge, SeenLink: Boolean;
  Sq: string;
  Po: TCsProtectOption;
  PV: array[TCsProtectOption] of string;
  Cf: TXlCfRaw;
  HfH, HfF: string;                                 // 拡張 S1：ヘッダー・フッター
begin
  SeenView := False; SeenFmt := False; SeenCols := False; SeenData := False; SeenMerge := False; SeenLink := False;
  X := TXlPull.Create(ABuf, ALen);
  B := TXlSB.Create(AR, AName);
  try
    if X.Next <> xtStart then X.Bad;               // 根
    while X.NextChild do
    begin
      L := X.Local;
      B.NoteRoot(L, X.Attr('count'));
      if not SeenView and (L = 'sheetViews') then
      begin
        SeenView := True;
        SeenSv := False;
        while X.NextChild do
          if not SeenSv and X.IsName('sheetView') then
          begin
            SeenSv := True;
            B.SetView(X.Attr('showGridLines'), X.Attr('showRowColHeaders'));
            SeenPane := False;
            while X.NextChild do
            begin
              if not SeenPane and X.IsName('pane') then
              begin
                SeenPane := True;
                B.SetPane(X.Attr('state'), X.Attr('xSplit'), X.Attr('ySplit'));
              end;
              X.Skip;
            end;
          end
          else X.Skip;
      end
      else if L = 'sheetPr' then
      begin
        { 拡張 S1：ページに合わせる（pageSetUpPr の fitToPage） }
        while X.NextChild do
        begin
          if X.IsName('pageSetUpPr') then B.SetFitFlag(X.Attr('fitToPage'));
          X.Skip;
        end;
      end
      else if L = 'printOptions' then
      begin
        B.SetPrintOpts(X.Attr('gridLines'), X.Attr('headings'), X.Attr('horizontalCentered'), X.Attr('verticalCentered'));
        X.Skip;
      end
      else if L = 'pageMargins' then
      begin
        B.SetMargins(X.Attr('left'), X.Attr('right'), X.Attr('top'), X.Attr('bottom'), X.Attr('header'), X.Attr('footer'));
        X.Skip;
      end
      else if L = 'pageSetup' then
      begin
        B.SetPageAttrs(X.Attr('paperSize'), X.Attr('orientation'), X.Attr('scale'), X.Attr('fitToWidth'), X.Attr('fitToHeight'),
          X.Attr('pageOrder'));
        X.Skip;
      end
      else if L = 'headerFooter' then
      begin
        HfH := ''; HfF := '';
        while X.NextChild do
          if X.IsName('oddHeader') then HfH := X.ReadTextWs
          else if X.IsName('oddFooter') then HfF := X.ReadTextWs
          else X.Skip;
        B.SetHeaderFooter(HfH, HfF);
      end
      else if (L = 'rowBreaks') or (L = 'colBreaks') then
      begin
        while X.NextChild do
        begin
          if X.IsName('brk') then B.AddBreak(L = 'rowBreaks', X.Attr('id'));
          X.Skip;
        end;
      end
      else if L = 'sheetProtection' then
      begin
        { 段階 F9 }
        for Po := Low(TCsProtectOption) to High(TCsProtectOption) do PV[Po] := X.Attr(CsProtectNames[Po]);
        B.SetProtect(X.Attr('password'), X.Attr('sheet'), X.Attr('hashValue'), PV);
        X.Skip;
      end
      else if not SeenFmt and (L = 'sheetFormatPr') then
      begin
        SeenFmt := True;
        B.SetFormat(X.HasAttr('defaultColWidth'), X.Attr('defaultColWidth'), X.HasAttr('defaultRowHeight'), X.Attr('defaultRowHeight'));
        X.Skip;
      end
      else if not SeenCols and (L = 'cols') then
      begin
        { 列の書式は、セルより先に（木で読むときと、書式の番号の順を同じにする）。セルのあとにあれば、木で読む }
        if SeenData then X.Bad;
        SeenCols := True;
        while X.NextChild do
        begin
          if X.IsName('col') then
            B.AddCol(X.Attr('min'), X.Attr('max'), X.HasAttr('width'), X.Attr('width'), X.Attr('hidden'), X.HasAttr('style'), X.Attr('style'));
          X.Skip;
        end;
      end
      else if not SeenData and (L = 'sheetData') then
      begin
        SeenData := True;
        while X.NextChild do
          if X.IsName('row') and B.BeginRow(X.Attr('r'), X.Attr('customHeight'), X.HasAttr('ht'), X.Attr('ht'), X.Attr('hidden'),
               X.Attr('customFormat'), X.Attr('s')) then
          begin
            while X.NextChild do
              if X.IsName('c') then XlPullCell(X, B) else X.Skip;
          end
          else X.Skip;
      end
      else if not SeenMerge and (L = 'mergeCells') then
      begin
        SeenMerge := True;
        while X.NextChild do
        begin
          if X.IsName('mergeCell') then B.AddMerge(X.Attr('ref'));
          X.Skip;
        end;
      end
      else if not SeenLink and (L = 'hyperlinks') then
      begin
        SeenLink := True;
        while X.NextChild do
        begin
          if X.IsName('hyperlink') then B.AddLink(X.Attr('ref'), X.AttrLocal('id'), X.Attr('location'));
          X.Skip;
        end;
      end
      else if L = 'conditionalFormatting' then
      begin
        { 段階 F5 }
        Sq := X.Attr('sqref');
        while X.NextChild do
          if X.IsName('cfRule') then
          begin
            Cf := Default(TXlCfRaw);
            Cf.Sqref := Sq;
            Cf.Typ := X.Attr('type'); Cf.Dxf := X.Attr('dxfId'); Cf.Prio := X.Attr('priority');
            Cf.Op := X.Attr('operator'); Cf.Stop := X.Attr('stopIfTrue'); Cf.Rank := X.Attr('rank');
            Cf.Bottom := X.Attr('bottom'); Cf.Percent := X.Attr('percent'); Cf.Above := X.Attr('aboveAverage');
            Cf.EqAvg := X.Attr('equalAverage'); Cf.StdDev := X.Attr('stdDev'); Cf.Text := X.Attr('text');
            while X.NextChild do
              if X.IsName('formula') then XlCfAddF(Cf, X.ReadText)
              else if X.IsName('colorScale') or X.IsName('dataBar') or X.IsName('iconSet') then
              begin
                if X.IsName('dataBar') then
                begin
                  Cf.BarMin := X.Attr('minLength'); Cf.BarMax := X.Attr('maxLength');
                end;
                if X.IsName('iconSet') then
                begin
                  Cf.IconName := X.Attr('iconSet'); Cf.Rev := X.Attr('reverse');
                end;
                Cf.ShowVal := X.Attr('showValue');
                while X.NextChild do
                begin
                  if X.IsName('cfvo') then XlCfAddVo(Cf, X.Attr('type'), X.Attr('val'), X.Attr('gte'))
                  else if X.IsName('color') then
                    XlCfAddCol(Cf, X.Attr('auto'), X.Attr('rgb'), X.Attr('indexed'), X.Attr('theme'), X.Attr('tint'));
                  X.Skip;
                end;
              end
              else X.Skip;
            B.AddCf(Cf);
          end
          else X.Skip;
      end
      else X.Skip;
    end;
    if X.Next <> xtEof then X.Bad;
    Result := B.Finish(ADefRows, ADefCols);
  finally
    B.Free;
    X.Free;
  end;
end;

{ 1 枚のシートの XML を読む（木を作らずに読めなければ、木で読む） }
function XlSheetToJsonBody(AR: TXlReader; const APath, AName: string; ADefRows, ADefCols: Integer): TJSONObject;
var
  I, St: Integer;
  M: TMemoryStream;
begin
  if not CsXlsxUseDom then
  begin
    I := AR.Files.IndexOf(APath);
    if I >= 0 then
    begin
      M := TMemoryStream(AR.Files.Objects[I]);
      if XlPullable(PChar(M.Memory), M.Size, St) then
      try
        Result := XlSheetToJsonPull(AR, PChar(M.Memory) + St, M.Size - St, AName, ADefRows, ADefCols);
        Inc(CsXlsxPullCount);
        Exit;
      except
        on EXlPull do ;                             // 木で読む
      end;
    end;
  end;
  Result := XlSheetToJsonDom(AR, APath, AName, ADefRows, ADefCols);
end;
