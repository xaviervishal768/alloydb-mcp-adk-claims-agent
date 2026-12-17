-- Task 5: Create a vector index on abstract_embeddings to accelerate similarity queries.
-- Note: The lab creates an IVFFlat index with vector_l2_ops. For production cosine-distance (<=>)
-- workloads at scale, consider vector_cosine_ops or AlloyDB's ScaNN index (USING scann).

CREATE INDEX IF NOT EXISTS customer_records_abstract_embeddings_idx
ON customer_records_data
USING ivfflat (abstract_embeddings vector_l2_ops)
WITH (lists = 100);
