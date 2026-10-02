//! Engine addresses from `Hades2.pdb`.
//!
//! The PDB ships beside the executable and names, as public symbols, every
//! engine function and global the mod uses, including the Lua C API, which
//! the executable does not export (spike W0). Public symbols give section
//! offsets; the PDB's own address map turns them into offsets from the image
//! base. A PDB from another build would give wrong addresses, so it is used
//! only if its GUID and age match the executable's CodeView record.

use std::collections::HashMap;

use pdb::FallibleIterator;

use crate::pe;

/// Addresses of the public symbols that were asked for, by decorated name.
pub struct Symbols(HashMap<String, usize>);

impl Symbols {
    pub fn get(&self, name: &str) -> Option<usize> {
        self.0.get(name).copied()
    }

    pub fn len(&self) -> usize {
        self.0.len()
    }
}

/// Reads the PDB beside the executable, keeping the symbols named in `names`
/// and those whose names start with one of `prefixes`.
pub fn load(names: &[&str], prefixes: &[&str]) -> Result<Symbols, String> {
    let path = std::env::current_exe().map_err(|e| e.to_string())?.with_extension("pdb");
    let fail = |e: pdb::Error| format!("{}: {e}", path.display());
    let file = std::fs::File::open(&path).map_err(|e| format!("{}: {e}", path.display()))?;
    let mut pdb = pdb::PDB::open(file).map_err(fail)?;

    let (guid, age) = pe::codeview().ok_or("the executable has no CodeView record")?;
    let info = pdb.pdb_information().map_err(fail)?;
    let (d1, d2, d3, d4) = info.guid.as_fields();
    let mut pdb_guid = [0u8; 16];
    pdb_guid[0..4].copy_from_slice(&d1.to_le_bytes());
    pdb_guid[4..6].copy_from_slice(&d2.to_le_bytes());
    pdb_guid[6..8].copy_from_slice(&d3.to_le_bytes());
    pdb_guid[8..16].copy_from_slice(d4);
    let pdb_age = pdb.debug_information().map_err(fail)?.age();
    if pdb_guid != guid || pdb_age.is_some_and(|a| a != age) {
        return Err(format!("{} was not built with this executable", path.display()));
    }

    let address_map = pdb.address_map().map_err(fail)?;
    let table = pdb.global_symbols().map_err(fail)?;
    let base = pe::exe_base();
    let mut found = HashMap::new();
    let mut symbols = table.iter();
    while let Some(symbol) = symbols.next().map_err(fail)? {
        let Ok(pdb::SymbolData::Public(public)) = symbol.parse() else { continue };
        let name = public.name.to_string();
        if !names.contains(&name.as_ref()) && !prefixes.iter().any(|p| name.starts_with(p)) {
            continue;
        }
        if let Some(rva) = public.offset.to_rva(&address_map) {
            found.insert(name.into_owned(), base + rva.0 as usize);
        }
    }
    Ok(Symbols(found))
}
