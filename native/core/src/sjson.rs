//! A tolerant reader for SJSON, the simplified JSON the game's data files
//! are written in.
//!
//! What it accepts, as found in the game's text files:
//! - A byte order mark at the start, and `\r\n` or `\n` line ends.
//! - Comments: `// to the end of the line` and `/* block */`.
//! - Keys bare (`Id`) or quoted, followed by `=` or `:`.
//! - Commas between items optional, and allowed after the last one.
//! - A root object with or without its braces.
//! - Quoted strings with JSON escapes. `\"`, `\\`, `\/`, `\b`, `\f`, `\n`,
//!   `\r`, `\t` and `\uXXXX` are decoded; any other escape, such as `\[`,
//!   is kept as written, backslash and all, because the game's text markup
//!   gives it meaning (`\[` is a literal bracket, `[` starts markup).
//! - Triple-quoted strings (`"""text"""`), taken verbatim with no escapes.
//!   A run of more than three quotes at either end belongs to the text, so
//!   `""""Quoted," she said"""` opens with a quote. The files indent these
//!   strings to match the code around them, while the same texts written as
//!   plain strings in other languages have no such space, so each line's
//!   leading spaces and tabs and the whole string's surrounding whitespace
//!   are removed.
//! - Bare values (numbers, `true`, `false`, `null`), kept as their text.

/// A parsed value.
#[derive(Debug, Clone, PartialEq)]
pub enum Value {
    String(String),
    /// An unquoted value, such as a number or `true`, as written.
    Bare(String),
    /// Fields in file order; a repeated key keeps both.
    Object(Vec<(String, Value)>),
    Array(Vec<Value>),
}

impl Value {
    /// The first field of an object with this key.
    pub fn get(&self, key: &str) -> Option<&Value> {
        match self {
            Value::Object(fields) => fields.iter().find(|(k, _)| k == key).map(|(_, v)| v),
            _ => None,
        }
    }

    /// The text of a string or bare value.
    pub fn as_str(&self) -> Option<&str> {
        match self {
            Value::String(text) | Value::Bare(text) => Some(text),
            _ => None,
        }
    }
}

/// Parses a whole document. Errors name the line where parsing stopped.
pub fn parse(text: &str) -> Result<Value, String> {
    let mut parser = Parser { text, bytes: text.as_bytes(), pos: 0 };
    if text.starts_with('\u{feff}') {
        parser.pos = '\u{feff}'.len_utf8();
    }
    let result = parser.document();
    result.map_err(|message| format!("line {}: {message}", parser.line()))
}

struct Parser<'a> {
    text: &'a str,
    bytes: &'a [u8],
    pos: usize,
}

/// Bytes that end a bare key or value.
fn is_delimiter(byte: u8) -> bool {
    byte.is_ascii_whitespace() || matches!(byte, b',' | b'{' | b'}' | b'[' | b']' | b'=' | b':' | b'"')
}

impl Parser<'_> {
    fn line(&self) -> usize {
        1 + self.bytes[..self.pos.min(self.bytes.len())].iter().filter(|&&b| b == b'\n').count()
    }

    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn rest_starts_with(&self, prefix: &[u8]) -> bool {
        self.bytes[self.pos..].starts_with(prefix)
    }

    /// Skips whitespace, commas and comments.
    fn skip(&mut self) -> Result<(), String> {
        while let Some(byte) = self.peek() {
            if byte.is_ascii_whitespace() || byte == b',' {
                self.pos += 1;
            } else if self.rest_starts_with(b"//") {
                self.pos = self.find_from(self.pos, b"\n").unwrap_or(self.bytes.len());
            } else if self.rest_starts_with(b"/*") {
                let end = self.find_from(self.pos + 2, b"*/").ok_or("unclosed block comment")?;
                self.pos = end + 2;
            } else {
                break;
            }
        }
        Ok(())
    }

    fn find_from(&self, start: usize, needle: &[u8]) -> Option<usize> {
        self.bytes[start..].windows(needle.len()).position(|w| w == needle).map(|i| start + i)
    }

    fn document(&mut self) -> Result<Value, String> {
        self.skip()?;
        let value = match self.peek() {
            Some(b'{' | b'[') => self.value()?,
            _ => Value::Object(self.fields(None)?),
        };
        self.skip()?;
        match self.peek() {
            None => Ok(value),
            Some(_) => Err("text after the document".into()),
        }
    }

    fn value(&mut self) -> Result<Value, String> {
        self.skip()?;
        match self.peek() {
            None => Err("unexpected end of file".into()),
            Some(b'{') => {
                self.pos += 1;
                Ok(Value::Object(self.fields(Some(b'}'))?))
            }
            Some(b'[') => {
                self.pos += 1;
                let mut items = Vec::new();
                loop {
                    self.skip()?;
                    match self.peek() {
                        None => return Err("unclosed array".into()),
                        Some(b']') => {
                            self.pos += 1;
                            return Ok(Value::Array(items));
                        }
                        Some(_) => items.push(self.value()?),
                    }
                }
            }
            Some(b'"') if self.rest_starts_with(b"\"\"\"") => self.triple_quoted().map(Value::String),
            Some(b'"') => self.quoted().map(Value::String),
            Some(b'}' | b']' | b'=' | b':') => Err("expected a value".into()),
            Some(_) => Ok(Value::Bare(self.bare().to_owned())),
        }
    }

    /// Object fields up to the closing byte, or to the end of the file for a
    /// root without braces.
    fn fields(&mut self, close: Option<u8>) -> Result<Vec<(String, Value)>, String> {
        let mut fields = Vec::new();
        loop {
            self.skip()?;
            match self.peek() {
                None if close.is_none() => return Ok(fields),
                None => return Err("unclosed object".into()),
                Some(byte) if Some(byte) == close => {
                    self.pos += 1;
                    return Ok(fields);
                }
                Some(_) => {}
            }
            let key = match self.peek() {
                Some(b'"') => self.quoted()?,
                _ => self.bare().to_owned(),
            };
            if key.is_empty() {
                return Err("expected a key".into());
            }
            self.skip()?;
            match self.peek() {
                Some(b'=' | b':') => self.pos += 1,
                _ => return Err(format!("expected = after {key}")),
            }
            let value = self.value()?;
            fields.push((key, value));
        }
    }

    fn bare(&mut self) -> &str {
        let start = self.pos;
        while self.peek().is_some_and(|b| !is_delimiter(b)) && !self.rest_starts_with(b"//") && !self.rest_starts_with(b"/*")
        {
            self.pos += 1;
        }
        // Delimiters are ASCII, so the slice falls on character boundaries.
        &self.text[start..self.pos]
    }

    fn quoted(&mut self) -> Result<String, String> {
        self.pos += 1;
        let mut out = String::new();
        let mut run = self.pos;
        loop {
            match self.peek() {
                None => return Err("unclosed string".into()),
                Some(b'"') => {
                    out.push_str(&self.text[run..self.pos]);
                    self.pos += 1;
                    return Ok(out);
                }
                Some(b'\\') => {
                    out.push_str(&self.text[run..self.pos]);
                    self.pos += 1;
                    self.escape(&mut out)?;
                    run = self.pos;
                }
                Some(_) => self.pos += 1,
            }
        }
    }

    /// Decodes the escape after a backslash.
    fn escape(&mut self, out: &mut String) -> Result<(), String> {
        let Some(byte) = self.peek() else { return Err("unclosed string".into()) };
        let decoded = match byte {
            b'"' => '"',
            b'\\' => '\\',
            b'/' => '/',
            b'b' => '\u{8}',
            b'f' => '\u{c}',
            b'n' => '\n',
            b'r' => '\r',
            b't' => '\t',
            b'u' => {
                let code = self
                    .text
                    .get(self.pos + 1..self.pos + 5)
                    .and_then(|hex| u32::from_str_radix(hex, 16).ok())
                    .and_then(char::from_u32);
                if let Some(c) = code {
                    out.push(c);
                    self.pos += 5;
                    return Ok(());
                }
                out.push('\\');
                return Ok(());
            }
            _ => {
                // Kept as written; the character after the backslash is
                // copied with the text that follows it.
                out.push('\\');
                return Ok(());
            }
        };
        out.push(decoded);
        self.pos += 1;
        Ok(())
    }

    fn triple_quoted(&mut self) -> Result<String, String> {
        let start = self.pos + 3;
        let mut end = self.find_from(start, b"\"\"\"").ok_or("unclosed triple-quoted string")?;
        while self.bytes.get(end + 3) == Some(&b'"') {
            end += 1;
        }
        self.pos = end + 3;
        Ok(dedent(&self.text[start..end]))
    }
}

/// A triple-quoted string's text without its indentation: each line's
/// leading spaces and tabs and the whole text's surrounding whitespace
/// removed, with `\n` line ends.
fn dedent(raw: &str) -> String {
    let lines: Vec<&str> = raw.lines().map(|line| line.trim_start_matches([' ', '\t']).trim_end_matches('\r')).collect();
    lines.join("\n").trim().to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn s(text: &str) -> Value {
        Value::String(text.into())
    }

    #[test]
    fn game_text_file_shape() {
        let text = "\u{feff}{\r\n  /*\r\n  generated\r\n  */\r\n  lang = \"en\"\r\n  Texts = [\r\n    {\r\n      Id = \"A\"\r\n      DisplayName = \"Hi\"\r\n      OverwriteLocalization = true,\r\n    },\r\n    // a note\r\n    { Id = \"B\" InheritFrom = \"A\" DisplayNameMaxLength = 25 }\r\n  ]\r\n}\r\n";
        let doc = parse(text).unwrap();
        assert_eq!(doc.get("lang"), Some(&s("en")));
        let Some(Value::Array(texts)) = doc.get("Texts") else { panic!("no Texts") };
        assert_eq!(texts.len(), 2);
        assert_eq!(texts[0].get("OverwriteLocalization"), Some(&Value::Bare("true".into())));
        assert_eq!(texts[1].get("InheritFrom").and_then(Value::as_str), Some("A"));
        assert_eq!(texts[1].get("DisplayNameMaxLength").and_then(Value::as_str), Some("25"));
    }

    #[test]
    fn root_without_braces_and_colons() {
        let doc = parse("a = 1\n\"b c\": [1 2, 3]\nd = {}").unwrap();
        assert_eq!(doc.get("a"), Some(&Value::Bare("1".into())));
        assert_eq!(doc.get("b c"), Some(&Value::Array(vec![Value::Bare("1".into()), Value::Bare("2".into()), Value::Bare("3".into())])));
        assert_eq!(doc.get("d"), Some(&Value::Object(vec![])));
    }

    #[test]
    fn escapes() {
        let doc = parse(r#"{ a = "x\"y\\z\n\té \[1\] @GUI\\Icons" }"#).unwrap();
        assert_eq!(doc.get("a"), Some(&s("x\"y\\z\n\té \\[1\\] @GUI\\Icons")));
    }

    #[test]
    fn utf8_text() {
        let doc = parse("{ a = \"日本語 Ελληνικά\" b = 2 }").unwrap();
        assert_eq!(doc.get("a"), Some(&s("日本語 Ελληνικά")));
    }

    #[test]
    fn triple_quoted() {
        let doc = parse("{ a = \"\"\"\r\n      First line.\r\n\r\n      Second, \"quoted\" \\n kept.\r\n    \"\"\" }").unwrap();
        assert_eq!(doc.get("a"), Some(&s("First line.\n\nSecond, \"quoted\" \\n kept.")));
    }

    #[test]
    fn triple_quoted_with_quote_runs() {
        let doc = parse("{ a = \"\"\"\"Riverenza\", eh?\"\"\" b = \"\"\"{#Emph}\"Basta!\"\"\"\" }").unwrap();
        assert_eq!(doc.get("a"), Some(&s("\"Riverenza\", eh?")));
        assert_eq!(doc.get("b"), Some(&s("{#Emph}\"Basta!\"")));
    }

    #[test]
    fn empty_strings() {
        let doc = parse("{ a = \"\" b = \"\"\"\n   \"\"\" }").unwrap();
        assert_eq!(doc.get("a"), Some(&s("")));
        assert_eq!(doc.get("b"), Some(&s("")));
    }

    #[test]
    fn errors_name_the_line() {
        let err = parse("{\n a = \"x\"\n b = \n}").unwrap_err();
        assert!(err.starts_with("line 4:"), "{err}");
        assert!(parse("{ a = \"x }").is_err());
        assert!(parse("{ a = 1 ").is_err());
        assert!(parse("{ a = 1 } b").is_err());
        assert!(parse("{ /* open").is_err());
    }
}
