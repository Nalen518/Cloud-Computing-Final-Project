TEXT_LIMITS = {"name": 100, "unit": 20}
FOLDER_LIMIT = 50
DEFAULT_FOLDER = "Unsorted"
MAX_INT = 4294967295


def validate_item(data):
    if not isinstance(data, dict):
        return None, "body must be a JSON object"
    clean = {}
    for field, limit in TEXT_LIMITS.items():
        value = data.get(field)
        if not isinstance(value, str) or not value.strip():
            return None, f"'{field}' is required and must be a non-empty string"
        if len(value.strip()) > limit:
            return None, f"'{field}' must be at most {limit} characters"
        clean[field] = value.strip()
    for field in ("quantity", "reorderLevel"):
        value = data.get(field)
        if isinstance(value, bool) or not isinstance(value, int) or not 0 <= value <= MAX_INT:
            return None, f"'{field}' is required and must be a whole number, 0 or more"
        clean[field] = value
    folder = data.get("folder")
    if folder is None or (isinstance(folder, str) and not folder.strip()):
        folder = DEFAULT_FOLDER
    if not isinstance(folder, str) or len(folder.strip()) > FOLDER_LIMIT:
        return None, f"'folder' must be text of at most {FOLDER_LIMIT} characters"
    clean["folder"] = folder.strip()
    return clean, None
