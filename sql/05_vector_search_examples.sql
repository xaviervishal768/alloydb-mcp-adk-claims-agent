-- Task 4: Perform real-time vector similarity search in AlloyDB using cosine distance (<=>).

SELECT
    id,
    title,
    abstract,
    1 - (abstract_embeddings <=> embedding('text-embedding-005', 'what should I do about water damage in my home?')::vector) AS similarity
FROM customer_records_data
ORDER BY abstract_embeddings <=> embedding('text-embedding-005', 'what should I do about water damage in my home?')::vector
LIMIT 10;
