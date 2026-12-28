//! Batch rename. Stage the whole selection before publishing its final names,
//! so a chain like photo1 → photo2 → photo3 never overwrites the second file.
use super::*;
use regex::{NoExpand, Regex, RegexBuilder};
use std::collections::HashSet;
use worker::Worker;

pub(super) fn parts(name: &str) -> (&str, &str) {
    let Some(last) = name.rfind('.') else {
        return (name, "");
    };
    if name[..last].trim_matches('.').is_empty() {
        return (name, "");
    }
    let split = if name[..last].ends_with(".tar") {
        last - 4
    } else {
        last
    };
    name.split_at(split)
}
fn title(s: &str) -> String {
    let mut first = true;
    let mut out = String::new();
    for c in s.chars() {
        if first {
            out.extend(c.to_uppercase())
        } else {
            out.extend(c.to_lowercase())
        }
        first = !c.is_uppercase() && !c.is_lowercase();
    }
    out
}
struct Rule<'a> {
    args: &'a Value,
    search: Option<Regex>,
    replacement: String,
}
impl<'a> Rule<'a> {
    fn new(args: &'a Value) -> Self {
        let pattern = strval(&args["buscar"]);
        let raw = args["regex"] == true;
        let search = if !pattern.is_empty() {
            let expr = if raw {
                pattern.to_string()
            } else {
                regex::escape(pattern)
            };
            RegexBuilder::new(&expr)
                .case_insensitive(args["caixaSensivel"] != true)
                .build()
                .ok()
        } else {
            None
        };
        let change = strval(&args["trocar"]);
        let mut replacement = change.to_owned();
        if raw {
            replacement = replacement.replace('$', "$$");
            if let Ok(rx) = Regex::new(r"\\(?:g<(\w+)>|([1-9][0-9]*))") {
                replacement = rx
                    .replace_all(&replacement, concat!("$$", "{$1$2}"))
                    .to_string();
            }
        }
        Self {
            args,
            search,
            replacement,
        }
    }
    fn make(&self, filename: &str, k: usize) -> Option<String> {
        let r = self.args;
        let (base, ext) = parts(filename);
        let (target, suffix) = if r["extensao"] == true {
            (filename, "")
        } else {
            (base, ext)
        };
        let new = match strval(&r["modo"]) {
            "" | "padrao" => {
                let mut pattern = strval(&r["padrao"]).trim().to_owned();
                if pattern.is_empty() {
                    pattern.push_str(base)
                }
                if !pattern.contains('#') {
                    pattern.push_str(" #")
                }
                let start = pattern.find('#')?;
                let width = pattern[start..].chars().take_while(|&c| c == '#').count();
                let value = r["inicio"]
                    .as_i64()
                    .unwrap_or(1)
                    .checked_add((k as i64).checked_mul(r["passo"].as_i64().unwrap_or(1))?)?;
                pattern.replace_range(start..start + width, &format!("{value:0width$}"));
                pattern + ext
            }
            "acrescentar" => format!(
                "{}{base}{}{ext}",
                strval(&r["prefixo"]),
                strval(&r["sufixo"])
            ),
            "caixa" => {
                let v = match strval(&r["caixa"]) {
                    "maiusculas" => target.to_uppercase(),
                    "titulo" => title(target),
                    _ => target.to_lowercase(),
                };
                v + suffix
            }
            "substituir" => {
                if strval(&r["buscar"]).is_empty() {
                    return Some(filename.to_owned());
                }
                let regex = self.search.as_ref()?;
                let value = if r["regex"] == true {
                    regex.replace_all(target, self.replacement.as_str())
                } else {
                    regex.replace_all(target, NoExpand(&self.replacement))
                };
                value.into_owned() + suffix
            }
            _ => return None,
        };
        Some(new)
    }
}
pub(super) fn preview(paths: &[PathBuf], rule: &Value) -> Value {
    let rule = Rule::new(rule);
    let sources: HashSet<_> = paths.iter().collect();
    let mut targets = HashSet::new();
    Value::Array(
        paths
            .iter()
            .enumerate()
            .map(|(k, p)| {
                let old = name(p);
                let new = rule.make(old, k).unwrap_or_default();
                let reason = if !valid_name(&new) {
                    "invalido"
                } else if old == new {
                    "igual"
                } else {
                    let target = p.with_file_name(&new);
                    if !targets.insert(target.clone()) {
                        "repetido"
                    } else if exists(&target) && !sources.contains(&target) {
                        "existe"
                    } else {
                        ""
                    }
                };
                json!({"de":p,"nome":old,"novo":new,"conflito":reason})
            })
            .collect(),
    )
}
pub(super) fn apply(w: &mut Worker, paths: &[PathBuf], rule: &Value) -> io::Result<()> {
    let rows = preview(paths, rule);
    let mut plan = vec![];
    for row in rows.as_array().into_iter().flatten() {
        let source = Path::new(strval(&row["de"]));
        match strval(&row["conflito"]) {
            "" => plan.push((source.into(), source.with_file_name(strval(&row["novo"])))),
            "igual" => {}
            why => return Err(err(tr(&format!("erro.lote.{why}")))),
        }
    }
    w.total(plan.len());
    commit(w, plan, true)
}
fn rollback(staged: &[(PathBuf, PathBuf, PathBuf)]) -> io::Result<()> {
    let mut error = None;
    for (tmp, src, _) in staged.iter().rev() {
        if let Err(e) = rename_new(tmp, &free(src)) {
            error = Some(err(format!("{}: {e}", tmp.display())))
        }
    }
    error.map_or(Ok(()), Err)
}
pub(super) fn commit(
    w: &mut Worker,
    plan: Vec<(PathBuf, PathBuf)>,
    record: bool,
) -> io::Result<()> {
    let id = random_id()?;
    let mut staged = vec![];
    for (i, (src, dst)) in plan.into_iter().enumerate() {
        let tmp = src.with_file_name(format!(".fyzen-explorer-{id}-{i}"));
        if let Err(e) = w.check().and_then(|()| rename_new(&src, &tmp)) {
            rollback(&staged)?;
            return Err(e);
        }
        staged.push((tmp, src, dst));
    }
    // Once staging succeeds finish every rename (even on cancellation), so
    // the user never has to recover random intermediate names.
    for (tmp, src, dst) in staged {
        let dst = free(&dst);
        w.current(&dst);
        let result = rename_new(&tmp, &dst).or_else(|e| {
            if e.kind() != io::ErrorKind::CrossesDevices {
                return Err(e);
            }
            w.copy_for_move(&tmp, &dst, None)
        });
        if let Err(e) = result {
            if let Err(e) = rename_new(&tmp, &free(&src)) {
                w.failed(&tmp, e)
            }
            w.failed(&src, e);
        } else if record && let Err(e) = w.record(&dst, Some(&src)) {
            w.failed(&dst, e)
        }
        w.advance(1, 0);
    }
    Ok(())
}
