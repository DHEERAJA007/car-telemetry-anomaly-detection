"""Retrieval-augmented assistant.

* Technical documents are chunked, embedded and stored in a FAISS index with
  their source file and page number (rag/vector_store/).
* Maintenance records, open alerts and the latest reading come straight from
  SQLite; they are never embedded.
* With ANTHROPIC_API_KEY set, an LLM writes the answer from that context only.
  Without it the assistant runs in retrieval-only mode and quotes the
  retrieved passages and records instead of generating new text.
"""
import json
import logging
import re
from datetime import datetime, timezone
from pathlib import Path

import numpy as np
from flask import current_app

from models import Alert

logger = logging.getLogger(__name__)

INDEX_FILE = "index.faiss"
CHUNKS_FILE = "chunks.json"
SUPPORTED_SUFFIXES = (".pdf", ".txt", ".md")
CHUNK_SIZE = 700
CHUNK_OVERLAP = 120

MAINTENANCE_WORDS = {"service", "serviced", "servicing", "maintenance", "history", "last",
                     "due", "replaced", "changed", "rotation", "rotated", "flush", "record",
                     "records", "odometer", "when", "oil", "filter"}
LIVE_STATE_WORDS = {"alert", "alerts", "warning", "warnings", "now", "current", "currently",
                    "status", "why", "latest", "reading", "readings", "active"}

RETRIEVAL_ONLY_NOTICE = ("Retrieval-only mode: no language model is configured, so this answer "
                         "quotes retrieved document passages and stored records directly. It does "
                         "not generate new reasoning or a diagnosis.")
INSUFFICIENT_ANSWER = ("I could not find enough evidence in the indexed documents or the vehicle "
                       "records to answer that reliably. Try rephrasing the question, or add the "
                       "relevant manual to data/manuals and re-run the ingestion.")


class IndexNotReadyError(RuntimeError):
    pass


class SentenceTransformerEmbedder:
    """Semantic embeddings. Downloads the model on first use."""
    default_min_score = 0.35

    def __init__(self, model_name):
        self.name = model_name
        self._model = None

    def encode(self, texts):
        if self._model is None:
            from sentence_transformers import SentenceTransformer
            self._model = SentenceTransformer(self.name)
        vectors = self._model.encode(list(texts), normalize_embeddings=True, convert_to_numpy=True)
        return np.asarray(vectors, dtype="float32")


class HashingEmbedder:
    """Offline lexical fallback (EMBEDDING_MODEL=hashing). Matches words, not meaning."""
    name = "hashing"
    default_min_score = 0.12

    def __init__(self):
        from sklearn.feature_extraction.text import HashingVectorizer
        self._vectorizer = HashingVectorizer(n_features=2048, alternate_sign=False, norm="l2",
                                             stop_words="english")

    def encode(self, texts):
        return self._vectorizer.transform(list(texts)).toarray().astype("float32")


def make_embedder(name):
    return HashingEmbedder() if name == "hashing" else SentenceTransformerEmbedder(name)


def extract_pages(path):
    """Return [(page_number, text)]. PDFs keep real page numbers; text files are page 1."""
    path = Path(path)
    if path.suffix.lower() == ".pdf":
        from pypdf import PdfReader
        reader = PdfReader(str(path))
        return [(i + 1, page.extract_text() or "") for i, page in enumerate(reader.pages)]
    return [(1, path.read_text(encoding="utf-8"))]


def split_sentences(text):
    text = re.sub(r"\s+", " ", text).strip()
    return [s for s in re.split(r"(?<=[.!?])\s+", text) if s]


def chunk_text(text, size=CHUNK_SIZE, overlap=CHUNK_OVERLAP):
    """Pack whole sentences into chunks of about `size` characters with overlap."""
    chunks, current = [], []
    for sentence in split_sentences(text):
        if current and len(" ".join(current + [sentence])) > size:
            chunks.append(" ".join(current))
            tail = []  # carry trailing sentences forward as overlap
            for s in reversed(current):
                if len(" ".join([s] + tail)) > overlap:
                    break
                tail.insert(0, s)
            current = tail
        current.append(sentence)
    if current:
        chunks.append(" ".join(current))
    return chunks


def build_index(manuals_dir, store_dir, embedder):
    """Chunk every supported document, embed it and write the FAISS index."""
    import faiss

    files = sorted(p for p in Path(manuals_dir).iterdir() if p.suffix.lower() in SUPPORTED_SUFFIXES)
    if not files:
        raise FileNotFoundError(f"No .pdf/.txt/.md documents found in {manuals_dir}")

    chunks = []
    for path in files:
        for page, text in extract_pages(path):
            for piece in chunk_text(text):
                chunks.append({"id": len(chunks), "source": path.name, "page": page, "text": piece})
    if not chunks:
        raise ValueError("Documents contained no extractable text (scanned PDFs need OCR first).")

    vectors = embedder.encode([c["text"] for c in chunks])
    index = faiss.IndexFlatIP(vectors.shape[1])  # inner product == cosine on normalised vectors
    index.add(vectors)

    store = Path(store_dir)
    store.mkdir(parents=True, exist_ok=True)
    faiss.write_index(index, str(store / INDEX_FILE))
    meta = {
        "embedding_model": embedder.name,
        "built_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "documents": [p.name for p in files],
        "chunks": chunks,
    }
    (store / CHUNKS_FILE).write_text(json.dumps(meta, indent=1), encoding="utf-8")
    return {"documents": len(files), "chunks": len(chunks), "embedding_model": embedder.name}


class RagService:
    def __init__(self, store_dir, embedder=None, min_score=None):
        self.store_dir = Path(store_dir)
        self._embedder = embedder
        self._min_score = min_score
        self._index = None
        self._meta = None
        self._error = None

    @classmethod
    def from_config(cls, config):
        return cls(config["VECTOR_STORE_DIR"], min_score=config.get("RAG_MIN_SCORE"))

    def _load(self):
        if self._index is not None:
            return
        index_path, chunks_path = self.store_dir / INDEX_FILE, self.store_dir / CHUNKS_FILE
        if not (index_path.exists() and chunks_path.exists()):
            raise IndexNotReadyError("The document index has not been built yet. "
                                     "Run `python rag/ingest_documents.py` from backend/.")
        import faiss
        self._index = faiss.read_index(str(index_path))
        self._meta = json.loads(chunks_path.read_text(encoding="utf-8"))
        if self._embedder is None:
            # Queries must be embedded with the same model that built the index.
            self._embedder = make_embedder(self._meta["embedding_model"])

    @property
    def min_score(self):
        if self._min_score is not None:
            return self._min_score
        return getattr(self._embedder, "default_min_score", 0.35)

    def status(self):
        try:
            self._load()
        except IndexNotReadyError as exc:
            return {"ready": False, "reason": str(exc)}
        except Exception as exc:
            return {"ready": False, "reason": f"failed to load index: {exc}"}
        return {"ready": True, "chunks": len(self._meta["chunks"]),
                "documents": self._meta["documents"],
                "embedding_model": self._meta["embedding_model"],
                "built_at": self._meta["built_at"]}

    def warm_up(self):
        """Load the index and embedding model ahead of the first question."""
        try:
            self._load()
            self._embedder.encode(["warm up"])
        except Exception as exc:  # the first real query will report the problem
            logger.warning("Assistant warm-up skipped: %s", exc)

    def retrieve(self, question, top_k=4):
        self._load()
        query = self._embedder.encode([question])
        scores, ids = self._index.search(query, min(top_k, self._index.ntotal))
        results = []
        for score, idx in zip(scores[0], ids[0]):
            if idx < 0:
                continue
            chunk = self._meta["chunks"][idx]
            results.append({**chunk, "score": round(float(score), 4)})
        return results


def _terms(text):
    return {w for w in re.findall(r"[a-z]+", text.lower()) if len(w) > 2}


def _wants(question, vocabulary):
    return bool(_terms(question) & vocabulary)


def _best_sentences(text, question, limit=2):
    sentences = split_sentences(text)
    q = _terms(question)
    ranked = sorted(range(len(sentences)), key=lambda i: -len(_terms(sentences[i]) & q))
    chosen = sorted(i for i in ranked[:limit] if _terms(sentences[i]) & q) or [0]
    return " ".join(sentences[i] for i in chosen)


def _describe_alert(alert):
    ev = alert["evidence"]
    if alert["origin"] == "ml":
        detail = f"unusual sensor pattern, flagged by {', '.join(ev.get('flagged_by', []))}"
    else:
        detail = f"{ev['field']} = {ev['value']:g} {ev['unit']} ({ev['condition']})"
    return f"{alert['alert_type']} [{alert['severity']}, {alert['origin']}, {alert['status']}]: {detail}"


def _describe_reading(t):
    return (f"reading #{t['id']} at {t['timestamp']}: speed {t['speed_kmh']:g} km/h, "
            f"{t['rpm']:g} rpm, coolant {t['coolant_temp_c']:g} °C, tyres "
            f"{t['tyre_pressure_psi']:g} psi, battery {t['battery_voltage_v']:g} V")


def _describe_record(r):
    notes = f": {r['notes']}" if r["notes"] else ""
    return f"{r['service_date']}, {r['odometer_km']:,} km, {r['service_type']}{notes}"


def _retrieval_only_answer(question, passages, records, alerts, latest):
    parts = []
    if alerts:
        parts.append("Open alerts:\n" + "\n".join(f"- {_describe_alert(a)}" for a in alerts))
    if latest:
        parts.append(f"Latest {_describe_reading(latest)}.")
    if records:
        parts.append("From the maintenance log:\n" +
                     "\n".join(f"- {_describe_record(r)}" for r in records))
    if passages:
        parts.append("From the documents:\n" + "\n".join(
            f"[{i}] {_best_sentences(p['text'], question)} ({p['source']}, p.{p['page']})"
            for i, p in enumerate(passages, start=1)))
    return "\n\n".join(parts)


LLM_SYSTEM_PROMPT = """You are the AutoMind AI vehicle assistant for a prototype connected-car app.
Answer the user's question using only the numbered context provided: document passages [D#],
maintenance records [M#], open alerts [A#] and the latest sensor reading [R].
Cite the items you rely on inline, e.g. [D2] or [M1]. If the context does not contain enough
information, say so plainly instead of guessing. Anomaly-model alerts indicate an unusual sensor
pattern, not a confirmed fault; do not present them as a diagnosis. Keep answers short and
practical, and recommend a qualified technician for safety-critical issues."""


def _llm_answer(question, passages, records, alerts, latest, config):
    import anthropic

    lines = [f"[D{i}] ({p['source']}, page {p['page']}) {p['text']}"
             for i, p in enumerate(passages, start=1)]
    lines += [f"[M{i}] {_describe_record(r)}" for i, r in enumerate(records, start=1)]
    lines += [f"[A{i}] {_describe_alert(a)}" for i, a in enumerate(alerts, start=1)]
    if latest:
        lines.append(f"[R] {_describe_reading(latest)}")
    prompt = "<context>\n" + "\n".join(lines) + f"\n</context>\n\nQuestion: {question}"

    client = anthropic.Anthropic(api_key=config["ANTHROPIC_API_KEY"])
    response = client.beta.messages.create(
        model=config["LLM_MODEL"],
        max_tokens=16000,
        system=LLM_SYSTEM_PROMPT,
        messages=[{"role": "user", "content": prompt}],
        output_config={"effort": "low"},
        # Server-side fallback: if the request is declined by a safety
        # classifier, the API retries it on a fallback model in the same call.
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
    )
    if response.stop_reason == "refusal":
        raise RuntimeError("the language model declined to answer")
    text = "".join(block.text for block in response.content if block.type == "text").strip()
    if not text:
        raise RuntimeError("the language model returned an empty answer")
    return text


def answer_question(question, vehicle, top_k=4):
    from services.maintenance_service import find_relevant_records
    from services.telemetry_service import latest_reading

    config = current_app.config
    rag = current_app.extensions["rag_service"]

    records = [r.to_dict() for r in find_relevant_records(vehicle, question)] \
        if _wants(question, MAINTENANCE_WORDS) else []
    alerts, latest = [], None
    if _wants(question, LIVE_STATE_WORDS):
        alerts = [a.to_dict() for a in Alert.query.filter(
            Alert.vehicle_id == vehicle.id, Alert.status.in_(("active", "acknowledged"))
        ).order_by(Alert.id.desc()).limit(5)]
        reading = latest_reading(vehicle)
        latest = reading.to_dict() if reading else None

    warnings = []
    try:
        retrieved = rag.retrieve(question, top_k)
    except IndexNotReadyError:
        if not (records or alerts or latest):
            raise
        retrieved = []
        warnings.append("Document index not built; answered from vehicle records only.")

    passages = [p for p in retrieved if p["score"] >= rag.min_score]
    sufficient = bool(passages or records or alerts)

    result = {
        "question": question,
        "vehicle_code": vehicle.vehicle_code,
        "sufficient_evidence": sufficient,
        "sources": [{"source": p["source"], "page": p["page"], "score": p["score"],
                     "chunk_id": p["id"], "excerpt": p["text"]} for p in passages],
        "maintenance_records": records,
        "open_alerts": alerts,
        "latest_telemetry": latest,
        "retrieval": {"top_k": top_k, "min_score": rag.min_score,
                      "below_threshold": len(retrieved) - len(passages)},
        "warnings": warnings,
    }

    if not sufficient:
        return {**result, "mode": "insufficient_evidence", "answer": INSUFFICIENT_ANSWER}

    if config.get("ANTHROPIC_API_KEY"):
        try:
            answer = _llm_answer(question, passages, records, alerts, latest, config)
            return {**result, "mode": "llm", "answer": answer}
        except Exception as exc:  # any LLM failure falls back to the honest retrieval answer
            logger.warning("LLM answer failed, falling back to retrieval-only: %s", exc)
            warnings.append(f"Language model unavailable ({exc.__class__.__name__}); "
                            "showing retrieval-only answer.")

    return {**result, "mode": "retrieval_only", "notice": RETRIEVAL_ONLY_NOTICE,
            "answer": _retrieval_only_answer(question, passages, records, alerts, latest)}
