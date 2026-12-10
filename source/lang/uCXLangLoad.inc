{ 言語の決定と、埋め込んだ .po の読み込み（CXLang_Design.md）。
  uCXLang（cx）と uCsLang（cxsheetcore）の implementation に、インクルードで取り込む。LCL は使わない。
  取り込む側が、先に次を宣言しておく：
    const LangResPrefix = 'CX_';        埋め込んだ .po の名前の前につける語（例：CX_EN）
  結果：LangCode（'ja'・'en'・…）。日本語（ja）は、ソースの resourcestring の値のまま。それ以外は .po で置き換える。 }

const
  { WebView2.ini の場所と、言語を書くセクション・キー }
  LANG_INI_NAME = 'WebView2.ini';
  LANG_INI_SECTION = 'CX';
  LANG_INI_KEY = 'Language';

var
  LangCode: string = 'ja';

{$IFDEF MSWINDOWS}
function LangGetUILanguage: Word; stdcall; external 'kernel32' name 'GetUserDefaultUILanguage';
function LangGetLocaleInfoW(Locale, LCType: LongWord; lpLCData: PWideChar; cchData: LongInt): LongInt;
  stdcall; external 'kernel32' name 'GetLocaleInfoW';
{$ENDIF}

{ 埋め込んだ .po（リソース）。無ければ nil }
function LangOpenPo(const ACode: string): TStream;
begin
  Result := nil;
  if ACode = '' then Exit;
  {$IFDEF MSWINDOWS}
  try
    Result := TResourceStream.Create(HInstance, LangResPrefix + UpperCase(ACode), RT_RCDATA);
  except
    Result := nil;
  end;
  {$ENDIF}
end;

function LangHasPo(const ACode: string): Boolean;
var
  S: TStream;
begin
  S := LangOpenPo(ACode);
  Result := S <> nil;
  S.Free;
end;

{ Windows の表示言語の ISO 639-1（ja・en・de …）。調べられなければ '' }
function LangOsCode: string;
{$IFDEF MSWINDOWS}
var
  Buf: array[0..15] of WideChar;
begin
  Result := '';
  FillChar(Buf, SizeOf(Buf), 0);
  if LangGetLocaleInfoW(LangGetUILanguage, $59 {LOCALE_SISO639LANGNAME}, @Buf[0], 16) > 0 then
    Result := LowerCase(string(UnicodeString(PWideChar(@Buf[0]))));
end;
{$ELSE}
begin
  Result := '';
end;
{$ENDIF}

{ ini の [CX] Language（小文字・前後の空白なし）。無い・読めないときは '' }
function LangIniCode: string;
var
  FileName: string;
  Ini: TIniFile;
begin
  Result := '';
  try
    FileName := ExtractFilePath(ParamStr(0)) + LANG_INI_NAME;
    if not FileExists(FileName) then Exit;
    Ini := TIniFile.Create(FileName);
    try
      Result := LowerCase(Trim(Ini.ReadString(LANG_INI_SECTION, LANG_INI_KEY, '')));
    finally
      Ini.Free;
    end;
  except
    Result := '';                { 読めない：例外は出さず、Windows の表示言語に任せる }
  end;
end;

{ ja か、.po を持っている言語なら True }
function LangUsable(const ACode: string): Boolean;
begin
  Result := (ACode = 'ja') or ((ACode <> '') and LangHasPo(ACode));
end;

{ 言語の決め方：① ini の Language ② Windows の表示言語 ③ en（①②が使えないとき） }
function LangPick: string;
begin
  Result := LangIniCode;
  if LangUsable(Result) then Exit;
  Result := LangOsCode;
  if LangUsable(Result) then Exit;
  Result := 'en';
end;

{ resourcestring の値を、.po の訳に置き換える（Translations の TPOFile を使う）。
  名前（ユニット名.名前）が合う項目だけを置き換える。.po に無い項目・訳が空の項目・fuzzy の項目は '' を返し、値はそのまま
  （cx と TCsheet の系統が、それぞれ .po を適用するので、'' を返さないと、先に適用した訳を、日本語に戻してしまう） }
function LangTranslate(Name, Value: AnsiString; Hash: LongInt; Arg: Pointer): AnsiString;
var
  Item: TPOFileItem;
begin
  Result := '';
  Item := TPOFile(Arg).FindPoItem(Name);
  if (Item <> nil) and (Item.Translation <> '') and (Pos('fuzzy', Item.Flags) = 0) then
    Result := Item.Translation;
end;

procedure LangApply;
var
  S: TStream;
  Po: TPOFile;
begin
  LangCode := LangPick;
  if LangCode = 'ja' then Exit;
  S := LangOpenPo(LangCode);
  if S = nil then Exit;
  try
    Po := TPOFile.Create(S);
    try
      SetResourceStrings(@LangTranslate, Po);
    finally
      Po.Free;
    end;
  finally
    S.Free;
  end;
end;
