-- =====================================================================
--  ColiBox - Création de la base de données (DDL)
--  SGBD : PostgreSQL
--  Les tables sont créées dans l'ordre des dépendances : d'abord celles
--  sans clef étrangère, puis celles qui les référencent.
--  Contraintes de domaine : CHECK (intervalle BETWEEN, énumération IN, longueur).
--
--  Politique de suppression :
--    - ON DELETE CASCADE sur l'héritage et sur les droits d'accès :
--      supprimer un utilisateur supprime son rôle et son compte.
--    - ON DELETE RESTRICT partout où la ligne porte de l'historique
--      (casier, colis, dépôt, retrait) : on ne supprime pas une consigne
--      qui contient des colis, on la met hors service (en_service = FALSE).
-- =====================================================================

-- Suppression des tables (ordre inverse de la création) pour pouvoir relancer le script
DROP TABLE IF EXISTS retrait;
DROP TABLE IF EXISTS depot;
DROP TABLE IF EXISTS colis;
DROP TABLE IF EXISTS casier;
DROP TABLE IF EXISTS acceder;
DROP TABLE IF EXISTS compte_web;
DROP TABLE IF EXISTS gestionnaire;
DROP TABLE IF EXISTS livreur;
DROP TABLE IF EXISTS destinataire;
DROP TABLE IF EXISTS consigne;
DROP TABLE IF EXISTS societe_livraison;
DROP TABLE IF EXISTS utilisateur;


-- ---------------------------------------------------------------------
-- 1. UTILISATEUR (entité générique : destinataire, livreur, gestionnaire)
--
--    type_utilisateur est le discriminant de la spécialisation. Il rend
--    l'héritage EXCLUSIF : les tables filles référencent le couple
--    (id_utilisateur, type_utilisateur), donc un utilisateur de type
--    « livreur » ne peut pas apparaître dans DESTINATAIRE.
-- ---------------------------------------------------------------------
CREATE TABLE utilisateur (
    id_utilisateur    SERIAL        PRIMARY KEY,
    type_utilisateur  VARCHAR(12)   NOT NULL,
    nom               VARCHAR(50)   NOT NULL,
    prenom            VARCHAR(50)   NOT NULL,
    email             VARCHAR(100)  NOT NULL UNIQUE,

    -- domaine défini en extension
    CONSTRAINT ck_utilisateur_type   CHECK (type_utilisateur IN
                                            ('destinataire', 'livreur', 'gestionnaire')),
    CONSTRAINT ck_utilisateur_nom    CHECK (TRIM(nom) <> ''),
    CONSTRAINT ck_utilisateur_prenom CHECK (TRIM(prenom) <> ''),
    -- l'email contient un @ qui n'est pas en première position
    CONSTRAINT ck_utilisateur_email  CHECK (POSITION('@' IN email) > 1),
    -- support de la clef étrangère composée des tables filles
    CONSTRAINT uq_utilisateur_type   UNIQUE (id_utilisateur, type_utilisateur)
);


-- ---------------------------------------------------------------------
-- 2. SOCIETE_LIVRAISON
-- ---------------------------------------------------------------------
CREATE TABLE societe_livraison (
    id_societe       SERIAL        PRIMARY KEY,
    nom_societe      VARCHAR(50)   NOT NULL UNIQUE,
    contact_support  CHAR(10),
    logo             BYTEA,

    CONSTRAINT ck_societe_nom     CHECK (TRIM(nom_societe) <> ''),
    -- numéro français : 10 caractères commençant par 0 (ex. 0800123456)
    CONSTRAINT ck_societe_contact CHECK (CHAR_LENGTH(contact_support) = 10
                                         AND SUBSTRING(contact_support, 1, 1) = '0')
);


-- ---------------------------------------------------------------------
-- 3. CONSIGNE
-- ---------------------------------------------------------------------
CREATE TABLE consigne (
    id_consigne    SERIAL        PRIMARY KEY,
    code_consigne  CHAR(12)      NOT NULL UNIQUE,
    nom_lieu       VARCHAR(100)  NOT NULL,
    code_postal    CHAR(5)       NOT NULL,
    adresse_rue    VARCHAR(255)  NOT NULL,
    en_service     BOOLEAN       NOT NULL DEFAULT TRUE,

    -- code envoyé par la borne : CONSIGNE_ suivi de 3 chiffres (ex. CONSIGNE_001)
    CONSTRAINT ck_consigne_code CHECK (CHAR_LENGTH(code_consigne) = 12
                                       AND SUBSTRING(code_consigne, 1, 9) = 'CONSIGNE_'),
    CONSTRAINT ck_consigne_lieu CHECK (TRIM(nom_lieu) <> ''),
    -- exactement 5 caractères (ex. 95000)
    CONSTRAINT ck_consigne_cp   CHECK (CHAR_LENGTH(code_postal) = 5),
    CONSTRAINT ck_consigne_rue  CHECK (TRIM(adresse_rue) <> '')
);


-- ---------------------------------------------------------------------
-- 4. DESTINATAIRE (est-un UTILISATEUR : la clef primaire est aussi clef étrangère)
-- ---------------------------------------------------------------------
CREATE TABLE destinataire (
    id_destinataire   INTEGER       PRIMARY KEY,
    type_utilisateur  VARCHAR(12)   NOT NULL DEFAULT 'destinataire',
    telephone         CHAR(10)      NOT NULL UNIQUE,
    adresse_postale   VARCHAR(255),
    notif_sms         BOOLEAN       NOT NULL DEFAULT FALSE,

    -- la clef étrangère porte sur le couple : elle impose que l'utilisateur
    -- référencé soit bien de type « destinataire » (spécialisation exclusive)
    CONSTRAINT ck_destinataire_type CHECK (type_utilisateur = 'destinataire'),
    CONSTRAINT fk_destinataire_utilisateur FOREIGN KEY (id_destinataire, type_utilisateur)
        REFERENCES utilisateur (id_utilisateur, type_utilisateur) ON DELETE CASCADE,
    -- mobile français (pour les SMS) : 10 caractères commençant par 06 ou 07
    CONSTRAINT ck_destinataire_tel CHECK (CHAR_LENGTH(telephone) = 10
                                          AND SUBSTRING(telephone, 1, 2) IN ('06', '07'))
);


-- ---------------------------------------------------------------------
-- 5. LIVREUR (est-un UTILISATEUR ; association EMPLOYER avec SOCIETE_LIVRAISON)
-- ---------------------------------------------------------------------
CREATE TABLE livreur (
    id_livreur        INTEGER      PRIMARY KEY,
    type_utilisateur  VARCHAR(12)  NOT NULL DEFAULT 'livreur',
    id_societe        INTEGER      NOT NULL,
    matricule_pro     CHAR(8)      NOT NULL UNIQUE,
    statut_actif      BOOLEAN      NOT NULL DEFAULT TRUE,

    CONSTRAINT ck_livreur_type CHECK (type_utilisateur = 'livreur'),
    CONSTRAINT fk_livreur_utilisateur FOREIGN KEY (id_livreur, type_utilisateur)
        REFERENCES utilisateur (id_utilisateur, type_utilisateur) ON DELETE CASCADE,
    -- une société employant des livreurs ne peut pas être supprimée
    CONSTRAINT fk_livreur_societe FOREIGN KEY (id_societe)
        REFERENCES societe_livraison (id_societe) ON DELETE RESTRICT,
    -- LIV- suivi de 4 caractères (ex. LIV-8992)
    CONSTRAINT ck_livreur_matricule CHECK (CHAR_LENGTH(matricule_pro) = 8
                                           AND SUBSTRING(matricule_pro, 1, 4) = 'LIV-')
);


-- ---------------------------------------------------------------------
-- 6. GESTIONNAIRE (est-un UTILISATEUR)
-- ---------------------------------------------------------------------
CREATE TABLE gestionnaire (
    id_gestionnaire   INTEGER      PRIMARY KEY,
    type_utilisateur  VARCHAR(12)  NOT NULL DEFAULT 'gestionnaire',
    matricule_pro     CHAR(8)      NOT NULL UNIQUE,
    role              VARCHAR(14)  NOT NULL,
    statut_actif      BOOLEAN      NOT NULL DEFAULT TRUE,

    CONSTRAINT ck_gestionnaire_type CHECK (type_utilisateur = 'gestionnaire'),
    CONSTRAINT fk_gestionnaire_utilisateur FOREIGN KEY (id_gestionnaire, type_utilisateur)
        REFERENCES utilisateur (id_utilisateur, type_utilisateur) ON DELETE CASCADE,
    -- GES- suivi de 4 caractères (ex. GES-0101)
    CONSTRAINT ck_gestionnaire_matricule CHECK (CHAR_LENGTH(matricule_pro) = 8
                                                AND SUBSTRING(matricule_pro, 1, 4) = 'GES-'),
    -- domaine défini en extension
    CONSTRAINT ck_gestionnaire_role CHECK (role IN ('administrateur', 'superviseur', 'operateur'))
);


-- ---------------------------------------------------------------------
-- 7. COMPTE_WEB (association POSSEDER : un gestionnaire a au plus un compte)
-- ---------------------------------------------------------------------
CREATE TABLE compte_web (
    id_compte        SERIAL       PRIMARY KEY,
    id_gestionnaire  INTEGER      NOT NULL UNIQUE,
    login            VARCHAR(50)  NOT NULL UNIQUE,
    mdp_hash         CHAR(60)     NOT NULL,

    CONSTRAINT fk_compte_gestionnaire FOREIGN KEY (id_gestionnaire)
        REFERENCES gestionnaire (id_gestionnaire) ON DELETE CASCADE,
    -- 3 à 50 caractères (ex. admin_gestion)
    CONSTRAINT ck_compte_login CHECK (CHAR_LENGTH(login) BETWEEN 3 AND 50),
    -- une empreinte bcrypt fait toujours 60 caractères
    CONSTRAINT ck_compte_hash  CHECK (CHAR_LENGTH(mdp_hash) = 60)
);


-- ---------------------------------------------------------------------
-- 8. ACCEDER (association n-n SOCIETE_LIVRAISON / CONSIGNE, même nom que dans le MCD)
--    Clef primaire composée des deux clefs étrangères.
-- ---------------------------------------------------------------------
CREATE TABLE acceder (
    id_societe      INTEGER  NOT NULL,
    id_consigne     INTEGER  NOT NULL,
    horaire_limite  TIME     NOT NULL,

    CONSTRAINT pk_acceder PRIMARY KEY (id_societe, id_consigne),
    -- un simple droit d'accès : il disparaît avec la société ou la consigne
    CONSTRAINT fk_acceder_societe FOREIGN KEY (id_societe)
        REFERENCES societe_livraison (id_societe) ON DELETE CASCADE,
    CONSTRAINT fk_acceder_consigne FOREIGN KEY (id_consigne)
        REFERENCES consigne (id_consigne) ON DELETE CASCADE,
    -- heure limite de dépôt : au plus tôt 06:00, au plus tard 23:59:59
    -- (23:59:59 correspond à une consigne accessible toute la journée)
    CONSTRAINT ck_acceder_horaire CHECK (horaire_limite BETWEEN '06:00:00' AND '23:59:59')
);


-- ---------------------------------------------------------------------
-- 9. CASIER (association CONTENIR : un casier appartient à une consigne)
-- ---------------------------------------------------------------------
CREATE TABLE casier (
    id_casier     SERIAL        PRIMARY KEY,
    id_consigne   INTEGER       NOT NULL,
    numero_porte  SMALLINT      NOT NULL,
    taille        CHAR(1)       NOT NULL,
    largeur_cm    DECIMAL(4,1)  NOT NULL,
    hauteur_cm    DECIMAL(4,1)  NOT NULL,
    etat_casier   VARCHAR(12)   NOT NULL DEFAULT 'libre',

    -- une consigne qui possède des casiers ne se supprime pas :
    -- on la met hors service avec en_service = FALSE
    CONSTRAINT fk_casier_consigne FOREIGN KEY (id_consigne)
        REFERENCES consigne (id_consigne) ON DELETE RESTRICT,
    -- un numéro de porte n'existe qu'une seule fois dans une consigne
    CONSTRAINT uq_casier_porte   UNIQUE (id_consigne, numero_porte),
    CONSTRAINT ck_casier_porte   CHECK (numero_porte BETWEEN 1 AND 99),
    CONSTRAINT ck_casier_taille  CHECK (taille IN ('S', 'M', 'L')),
    CONSTRAINT ck_casier_largeur CHECK (largeur_cm > 0 AND largeur_cm <= 100),
    CONSTRAINT ck_casier_hauteur CHECK (hauteur_cm > 0 AND hauteur_cm <= 100),
    CONSTRAINT ck_casier_etat    CHECK (etat_casier IN ('libre', 'occupe', 'hors_service'))
);


-- ---------------------------------------------------------------------
-- 10. COLIS (association DESTINER : un colis a un seul destinataire)
-- ---------------------------------------------------------------------
CREATE TABLE colis (
    id_colis          SERIAL        PRIMARY KEY,
    id_destinataire   INTEGER       NOT NULL,
    numero_suivi      VARCHAR(20)   NOT NULL UNIQUE,
    code_pin_retrait  CHAR(6)       NOT NULL UNIQUE,
    poids_kg          DECIMAL(4,2)  NOT NULL,

    CONSTRAINT fk_colis_destinataire FOREIGN KEY (id_destinataire)
        REFERENCES destinataire (id_destinataire) ON DELETE RESTRICT,
    -- 8 à 20 caractères (ex. FR993827163)
    CONSTRAINT ck_colis_suivi CHECK (CHAR_LENGTH(numero_suivi) BETWEEN 8 AND 20),
    -- exactement 6 caractères ; unique car la borne retrouve le colis avec ce seul code
    CONSTRAINT ck_colis_pin   CHECK (CHAR_LENGTH(code_pin_retrait) = 6),
    -- poids strictement positif, 30 kg maximum
    CONSTRAINT ck_colis_poids CHECK (poids_kg > 0 AND poids_kg <= 30)
);


-- ---------------------------------------------------------------------
-- 11. DEPOT (associations CONCERNER, EFFECTUER et OCCUPER)
-- ---------------------------------------------------------------------
CREATE TABLE depot (
    id_depot         SERIAL     PRIMARY KEY,
    id_colis         INTEGER    NOT NULL UNIQUE,  -- un colis n'est déposé qu'une fois
    id_livreur       INTEGER    NOT NULL,
    id_casier        INTEGER    NOT NULL,
    date_depot       TIMESTAMP  NOT NULL DEFAULT CURRENT_TIMESTAMP,
    date_expiration  TIMESTAMP  NOT NULL,

    -- un dépôt est une trace : rien de ce qu'il référence ne se supprime
    CONSTRAINT fk_depot_colis   FOREIGN KEY (id_colis)
        REFERENCES colis (id_colis) ON DELETE RESTRICT,
    CONSTRAINT fk_depot_livreur FOREIGN KEY (id_livreur)
        REFERENCES livreur (id_livreur) ON DELETE RESTRICT,
    CONSTRAINT fk_depot_casier  FOREIGN KEY (id_casier)
        REFERENCES casier (id_casier) ON DELETE RESTRICT,
    -- la date d'expiration est postérieure à la date de dépôt
    CONSTRAINT ck_depot_dates CHECK (date_expiration > date_depot)
);


-- ---------------------------------------------------------------------
-- 12. RETRAIT (association CLORE : un dépôt peut avoir plusieurs tentatives)
--     Pas de id_destinataire : il se retrouve par depot -> colis -> destinataire.
-- ---------------------------------------------------------------------
CREATE TABLE retrait (
    id_retrait      SERIAL      PRIMARY KEY,
    id_depot        INTEGER     NOT NULL,
    date_retrait    TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP,
    statut_retrait  VARCHAR(6)  NOT NULL,

    CONSTRAINT fk_retrait_depot  FOREIGN KEY (id_depot)
        REFERENCES depot (id_depot) ON DELETE RESTRICT,
    CONSTRAINT ck_retrait_statut CHECK (statut_retrait IN ('succes', 'echec'))
);

-- Un dépôt peut accumuler plusieurs tentatives en échec, mais il ne peut être
-- retiré qu'une seule fois : index unique partiel sur les retraits réussis.
-- La règle est portée par la base, donc le site web ne peut pas la contourner.
CREATE UNIQUE INDEX uq_retrait_succes_par_depot
    ON retrait (id_depot)
    WHERE statut_retrait = 'succes';
