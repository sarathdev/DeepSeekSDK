/// OpenAI-style error body: `{"error": {"message": "..."}}`.
struct APIErrorEnvelope: Decodable {
    struct Detail: Decodable {
        let message: String?
    }

    let error: Detail
}
