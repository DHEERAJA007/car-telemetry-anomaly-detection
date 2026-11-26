import pytest

from services import rag_service
from services.rag_service import HashingEmbedder, RagService, chunk_text

ASK = "/api/assistant/query"


def ask(client, question, **extra):
    return client.post(ASK, json={"question": question, **extra})


def test_chunking_respects_size_and_overlaps():
    text = " ".join(f"Sentence number {i} talks about coolant." for i in range(40))
    chunks = chunk_text(text, size=200, overlap=60)
    assert len(chunks) > 3
    assert all(len(c) <= 200 for c in chunks)
    assert chunks[0].split(". ")[-1] in chunks[1]  # last sentence carried over


def test_retrieval_returns_real_passages_with_metadata(vector_store):
    rag = RagService(vector_store, embedder=HashingEmbedder())
    results = rag.retrieve("tyre pressure psi low", top_k=3)
    top = results[0]
    assert top["source"] == "automind_demo_care_guide.pdf"
    assert top["page"] == 2  # the tyre section is page 2 of the demo PDF
    assert "psi" in top["text"]


def test_answer_cites_retrieved_document_passages(client):
    res = ask(client, "What should I do if the coolant temperature is too high?")
    assert res.status_code == 200
    body = res.get_json()
    assert body["mode"] == "retrieval_only"
    assert body["sufficient_evidence"] is True
    assert "no language model" in body["notice"]
    assert body["sources"], "expected at least one cited passage"
    source = body["sources"][0]
    assert source["source"] == "automind_demo_care_guide.pdf"
    assert source["page"] == 1
    assert "coolant" in source["excerpt"].lower()
    # The answer quotes the passage and names its page.
    assert "p.1" in body["answer"]


def test_unrelated_question_admits_insufficient_evidence(client):
    body = ask(client, "Who won the football world cup in 1966?").get_json()
    assert body["mode"] == "insufficient_evidence"
    assert body["sufficient_evidence"] is False
    assert body["sources"] == []
    assert "could not find enough evidence" in body["answer"]


def test_maintenance_question_uses_sqlite_records(client):
    client.post("/api/vehicles/AUTO-001/maintenance", json={
        "service_date": "2026-05-12", "odometer_km": 37410, "service_type": "Coolant flush",
        "notes": "Coolant drained and refilled."})
    body = ask(client, "When was the coolant last flushed?").get_json()
    assert body["maintenance_records"][0]["service_type"] == "Coolant flush"
    assert "2026-05-12" in body["answer"]


def test_alert_question_includes_live_state(client):
    client.post("/api/vehicles/AUTO-001/telemetry", json={
        "speed_kmh": 50, "rpm": 1900, "coolant_temp_c": 112, "tyre_pressure_psi": 33,
        "battery_voltage_v": 14.1})
    body = ask(client, "Why is there a coolant alert right now?").get_json()
    assert "high_coolant_temp" in [a["alert_type"] for a in body["open_alerts"]]
    assert body["latest_telemetry"]["coolant_temp_c"] == 112
    assert "Open alerts" in body["answer"]


def test_missing_index_returns_503(make_app, tmp_path):
    app = make_app(rag_service=RagService(tmp_path / "empty", embedder=HashingEmbedder()))
    res = ask(app.test_client(), "How do I check tyre pressure?")
    assert res.status_code == 503
    assert "ingest_documents.py" in res.get_json()["message"]


def test_missing_index_still_answers_from_records(make_app, tmp_path):
    app = make_app(rag_service=RagService(tmp_path / "empty", embedder=HashingEmbedder()))
    client = app.test_client()
    client.post("/api/vehicles/AUTO-001/maintenance", json={
        "service_date": "2026-02-03", "odometer_km": 33820, "service_type": "Tyre rotation"})
    body = ask(client, "When was the last tyre rotation service?").get_json()
    assert body["maintenance_records"]
    assert any("index not built" in w for w in body["warnings"])


@pytest.mark.parametrize("payload, field", [
    ({}, "question"),
    ({"question": "   "}, "question"),
    ({"question": "x" * 501}, "question"),
    ({"question": "tyres?", "top_k": 0}, "top_k"),
    ({"question": "tyres?", "top_k": "3"}, "top_k"),
])
def test_query_validation(client, payload, field):
    res = client.post(ASK, json=payload)
    assert res.status_code == 400
    assert field in res.get_json()["details"]


# ---------------------------------------------------------------- optional LLM path

@pytest.fixture
def llm_app(make_app):
    from config import TestConfig

    class LLMConfig(TestConfig):
        ANTHROPIC_API_KEY = "test-key"
    return make_app(LLMConfig)


def test_llm_answer_used_when_configured(llm_app, monkeypatch):
    monkeypatch.setattr(rag_service, "_llm_answer", lambda *a, **k: "Reduce load and stop [D1].")
    body = ask(llm_app.test_client(), "What if the coolant temperature is too high?").get_json()
    assert body["mode"] == "llm"
    assert body["answer"] == "Reduce load and stop [D1]."
    assert body["sources"]


def test_llm_failure_falls_back_to_retrieval(llm_app, monkeypatch):
    def boom(*args, **kwargs):
        raise ConnectionError("network down")
    monkeypatch.setattr(rag_service, "_llm_answer", boom)
    body = ask(llm_app.test_client(), "What if the coolant temperature is too high?").get_json()
    assert body["mode"] == "retrieval_only"
    assert any("Language model unavailable" in w for w in body["warnings"])


def test_llm_not_called_without_evidence(llm_app, monkeypatch):
    monkeypatch.setattr(rag_service, "_llm_answer",
                        lambda *a, **k: pytest.fail("LLM must not answer without evidence"))
    body = ask(llm_app.test_client(), "Who won the football world cup in 1966?").get_json()
    assert body["mode"] == "insufficient_evidence"
