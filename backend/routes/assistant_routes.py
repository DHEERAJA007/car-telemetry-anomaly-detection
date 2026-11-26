from flask import Blueprint, current_app, jsonify

from routes import get_json_body, get_vehicle_or_404, validation_error
from services.rag_service import IndexNotReadyError, answer_question

assistant_bp = Blueprint("assistant", __name__, url_prefix="/api/assistant")

MAX_QUESTION_LENGTH = 500


@assistant_bp.post("/query")
def query():
    body = get_json_body()
    question = body.get("question")
    errors = {}
    if not isinstance(question, str) or not question.strip():
        errors["question"] = "is required"
    elif len(question) > MAX_QUESTION_LENGTH:
        errors["question"] = f"must be at most {MAX_QUESTION_LENGTH} characters"

    top_k = body.get("top_k", current_app.config["RAG_TOP_K"])
    if isinstance(top_k, bool) or not isinstance(top_k, int) or not 1 <= top_k <= 10:
        errors["top_k"] = "must be an integer between 1 and 10"
    if errors:
        return validation_error(errors)

    vehicle = get_vehicle_or_404(body.get("vehicle_code", current_app.config["DEFAULT_VEHICLE_CODE"]))
    try:
        result = answer_question(question.strip(), vehicle, top_k=top_k)
    except IndexNotReadyError as exc:
        return jsonify({"error": "Service Unavailable", "message": str(exc)}), 503
    return jsonify(result)
