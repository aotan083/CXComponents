{ Copyright (c) 2026 aotan083
  SPDX-License-Identifier: MIT
  https://github.com/aotan083/CXComponents }
{ uCsLang - TCsheet の系統（cxsheetcore・cxgrid ほか）の、画面・メッセージの言語（CXLang_Design.md）
  環境: Lazarus 5.0 / FPC 3.2.2 / Windows 11 x64

  文字列は、各ユニットの resourcestring（値は日本語）。日本語以外のときは、このユニットが
  起動時に 1 回だけ、EXE に埋め込んだ .po（sheet.<言語>.po）で resourcestring の値を置き換える。
  言語は uCXLang（cx）と同じ決め方：WebView2.ini の [CX] Language → Windows の表示言語。
  ・LCL は使わない（cxsheetcore は LCL なしで使える）。
  ・resourcestring を持つユニットは、このユニットを uses に入れる（リンクされ、initialization が動く）。 }
unit uCsLang;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

{ 今の言語（'ja'・'en'・…）。日本語（ja）のとき resourcestring は、ソースの値のまま }
function CsLangCode: string;

{ 日本語か }
function CsLangIsJa: Boolean;

implementation

uses
  SysUtils, Classes, IniFiles, Translations{$IFDEF MSWINDOWS}, Windows{$ENDIF};

{$R ../lang/sheet.rc}

const
  { 埋め込んだ .po の名前の前につける語（SHEET_EN など） }
  LangResPrefix = 'SHEET_';

{$I ../lang/uCXLangLoad.inc}

function CsLangCode: string;
begin
  Result := LangCode;
end;

function CsLangIsJa: Boolean;
begin
  Result := LangCode = 'ja';
end;

initialization
  LangApply;
end.
