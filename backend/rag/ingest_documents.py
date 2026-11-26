"""Build the FAISS document index from data/manuals/.

Usage (from backend/):
    python rag/ingest_documents.py
    python rag/ingest_documents.py --embedding-model hashing   # offline, lexical only

Each chunk keeps its source file name and page number so answers can cite them.
"""
import argparse
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND_DIR))

from config import Config  # noqa: E402
from services.rag_service import build_index, make_embedder  # noqa: E402


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manuals-dir", default=Config.MANUALS_DIR)
    parser.add_argument("--store-dir", default=Config.VECTOR_STORE_DIR)
    parser.add_argument("--embedding-model", default=Config.EMBEDDING_MODEL)
    args = parser.parse_args()

    stats = build_index(args.manuals_dir, args.store_dir, make_embedder(args.embedding_model))
    print(f"Indexed {stats['chunks']} chunks from {stats['documents']} document(s) "
          f"with {stats['embedding_model']} -> {args.store_dir}")


if __name__ == "__main__":
    main()
