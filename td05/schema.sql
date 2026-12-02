-- TD 5 · Petit schéma de test
CREATE TABLE produits (
    id        INT IDENTITY(1,1) PRIMARY KEY,
    nom       NVARCHAR(100) NOT NULL,
    stock     INT NOT NULL DEFAULT 0,
    cree_le   DATETIME2 DEFAULT SYSUTCDATETIME()
);
INSERT INTO produits (nom, stock) VALUES (N'Vélo', 12), (N'Casque', 30), (N'Antivol', 45);
SELECT * FROM produits;
