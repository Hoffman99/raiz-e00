CREATE TABLE IF NOT EXISTS lotes (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    planta text NOT NULL CHECK (planta IN ('coatepec', 'huatusco', 'cordoba')),
    recibido date NOT NULL,
    procesado date NOT NULL CHECK (procesado >= recibido),
    catacion numeric(5,2) NOT NULL CHECK (catacion BETWEEN 0 AND 100),
    humedad numeric(5,2) NOT NULL CHECK (humedad BETWEEN 0 AND 100),
    responsable text NOT NULL
);
