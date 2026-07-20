//! A pure library crate. No binary target exists in the repository.

/// Returns a greeting produced by the library.
pub fn greeting() -> String {
    "hello from my-lib".to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn it_greets() {
        assert_eq!(greeting(), "hello from my-lib");
    }
}
