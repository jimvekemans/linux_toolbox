//! {{one_sentence}}

// Phase 2 stub: signatures are final, bodies are dummies.
// Phase 3: the test below starts RED against the dummy and goes GREEN once implemented.

#[derive(Debug, thiserror::Error)]
pub enum UrlError {
    #[error("url is empty")]
    Empty,
}

pub fn standardize_url(raw_url: &str) -> Result<String, UrlError> {
    Ok(raw_url.to_string()) // dummy
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn standardize_url_adds_https_when_scheme_missing() {
        assert_eq!(standardize_url("host.example").unwrap(), "https://host.example");
    }

    #[test]
    fn standardize_url_rejects_empty_input() {
        assert!(matches!(standardize_url("  "), Err(UrlError::Empty)));
    }
}
