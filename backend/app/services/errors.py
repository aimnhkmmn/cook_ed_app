class IngestError(Exception):
    """An expected, user-facing failure in the video-to-recipe pipeline.

    `code` is a stable machine-readable identifier (the app can switch on it),
    `message` is safe to show to the user, `status_code` is the HTTP status to use.
    """

    def __init__(self, code: str, message: str, status_code: int = 422):
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code
