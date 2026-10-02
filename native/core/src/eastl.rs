//! Reading the engine's EASTL containers.

/// Reads an `eastl::basic_string<char>`: 24 bytes, whose last byte is
/// negative when the text is on the heap (pointer, then length) and otherwise
/// holds 23 minus the length of text stored inline.
///
/// # Safety
/// `string` must point at a live `eastl::basic_string<char>`.
pub unsafe fn read_string(string: *const u8) -> String {
    // SAFETY: as the caller guarantees.
    unsafe {
        let last = string.add(23).cast::<i8>().read();
        let (data, len) = if last < 0 {
            (string.cast::<*const u8>().read(), string.add(8).cast::<usize>().read())
        } else {
            (string, 23 - last as usize)
        };
        if data.is_null() || len > 4096 {
            return String::new();
        }
        String::from_utf8_lossy(std::slice::from_raw_parts(data, len)).into_owned()
    }
}

/// The first and past-the-end pointers of an `eastl::vector`, which starts
/// with them.
///
/// # Safety
/// `vector` must point at a live `eastl::vector`.
pub unsafe fn vector_bounds(vector: *const u8) -> (usize, usize) {
    // SAFETY: as the caller guarantees.
    unsafe { (vector.cast::<usize>().read(), vector.add(8).cast::<usize>().read()) }
}
