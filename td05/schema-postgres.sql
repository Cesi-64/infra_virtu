-- TD 5 · Variante PostgreSQL
CREATE TABLE produits (
    id       SERIAL PRIMARY KEY,
    nom      VARCHAR(100) NOT NULL,
    stock    INT NOT NULL DEFAULT 0,
    cree_le  TIMESTAMP DEFAULT now()
);
INSERT INTO produits (nom, stock) VALUES ('Vélo', 12), ('Casque', 30), ('Antivol', 45);
SELECT * FROM produits;
