-- =====================================================================
--  ColiBox - Jeu de données (INSERT INTO)
--  À exécuter juste après colibox_ddl.sql (tables vides).
--  Pour les tables en SERIAL, l'identifiant n'est pas indiqué :
--  la base le génère dans l'ordre d'insertion (1, 2, 3...).
--
--  Les dates des dépôts et des retraits sont exprimées par rapport à
--  CURRENT_TIMESTAMP : le jeu de données reste donc valable quel que soit
--  le jour où le script est rejoué (démonstration, soutenance, tests).
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. UTILISATEUR
--    1 à 3 : destinataires | 4 à 6 : livreurs | 7 à 9 : gestionnaires
--    type_utilisateur rend la spécialisation exclusive.
-- ---------------------------------------------------------------------
INSERT INTO utilisateur (type_utilisateur, nom, prenom, email) VALUES
    ('destinataire', 'DIAGNE',       'Abdoulaye', 'abdmadg15@gmail.com'),       -- id 1
    ('destinataire', 'BAWOL',        'Amadou',    'amadoubawol@gmail.com'),     -- id 2
    ('destinataire', 'EL HOUDAIGUI', 'Mohamed',   'mohamed@gmail.com'),         -- id 3
    ('livreur',      'MESSI',        'Goat',      'legoat@gmail.com'),          -- id 4
    ('livreur',      'YAMAL',        'Lamine',    'lamineyamal@gmail.com'),     -- id 5
    ('livreur',      'BLANC',        'Laurent',   'laurentblanc@gmail.com'),    -- id 6
    ('gestionnaire', 'WICK',         'John',      'tuepasmonchien@gmail.com'),  -- id 7
    ('gestionnaire', 'MARTIN',       'Sarah',     'sarah.martin@gmail.com'),    -- id 8
    ('gestionnaire', 'PETIT',        'Emma',      'emma.petit@gmail.com');      -- id 9

-- ---------------------------------------------------------------------
-- 2. SOCIETE_LIVRAISON (logo non renseigné)
-- ---------------------------------------------------------------------
INSERT INTO societe_livraison (nom_societe, contact_support) VALUES
    ('Chronopost', '0969391391'),   -- id 1
    ('DPD',        '0970808508'),   -- id 2
    ('Amazon',     '0800947715');   -- id 3

-- ---------------------------------------------------------------------
-- 3. CONSIGNE
-- ---------------------------------------------------------------------
INSERT INTO consigne (code_consigne, nom_lieu, code_postal, adresse_rue, en_service) VALUES
    ('CONSIGNE_001', 'Pickup Cergy Gare',        '95000', '1 place de la Gare',            TRUE),   -- id 1
    ('CONSIGNE_002', 'Pickup Pontoise Centre',   '95300', '12 rue de l''Hôtel de Ville',   TRUE),   -- id 2
    ('CONSIGNE_003', 'Pickup Sannois Centre',    '95110', '8 boulevard Charles de Gaulle', TRUE),   -- id 3
    ('CONSIGNE_004', 'Pickup Cergy Maintenance', '95000', '5 rue des Ateliers',            FALSE);  -- id 4

-- ---------------------------------------------------------------------
-- 4. DESTINATAIRE (id = id_utilisateur 1 à 3)
-- ---------------------------------------------------------------------
INSERT INTO destinataire (id_destinataire, telephone, adresse_postale, notif_sms) VALUES
    (1, '0619860038', '12 rue Pierre Paul Retali, Sannois',  TRUE),
    (2, '0619727289', '1 avenue de la République, Cergy',    TRUE),
    (3, '0718367882', '21 rue de Paris, Pontoise',           FALSE);

-- ---------------------------------------------------------------------
-- 5. LIVREUR (id = id_utilisateur 4 à 6)
-- ---------------------------------------------------------------------
INSERT INTO livreur (id_livreur, id_societe, matricule_pro, statut_actif) VALUES
    (4, 1, 'LIV-0004', TRUE),    -- Chronopost
    (5, 2, 'LIV-0005', TRUE),    -- DPD
    (6, 3, 'LIV-0006', FALSE);   -- Amazon, livreur désactivé

-- ---------------------------------------------------------------------
-- 6. GESTIONNAIRE (id = id_utilisateur 7 à 9)
-- ---------------------------------------------------------------------
INSERT INTO gestionnaire (id_gestionnaire, matricule_pro, role, statut_actif) VALUES
    (7, 'GES-0007', 'administrateur', TRUE),
    (8, 'GES-0008', 'superviseur',    TRUE),
    (9, 'GES-0009', 'operateur',      FALSE);

-- ---------------------------------------------------------------------
-- 7. COMPTE_WEB
--    Empreintes bcrypt du mot de passe de démonstration « ColiBox2026! »
-- ---------------------------------------------------------------------
INSERT INTO compte_web (id_gestionnaire, login, mdp_hash) VALUES
    (7, 'john.admin',        '$2a$10$Ju8iKLz0mnKbplADwbHTzOGEsXdMQC/oITCC1mio4J4ojEEC1gKeW'),
    (8, 'sarah.superviseur', '$2a$10$dqgnI8nbXCZYKHHL2mzkBus1n0hlgt4tLcnp6K870oSMAvTmJj37G'),
    (9, 'emma.operateur',    '$2a$10$.4AU3hgDsXBz74RJIhjYAeSbTvmxO27qD7UCY0V8Yu64xLX0Av6kO');

-- ---------------------------------------------------------------------
-- 8. ACCEDER : quelle société peut utiliser quelle consigne, et jusqu'à quelle heure
--    23:59:59 = accessible toute la journée
-- ---------------------------------------------------------------------
INSERT INTO acceder (id_societe, id_consigne, horaire_limite) VALUES
    (1, 1, '23:59:59'),   -- Chronopost -> Cergy Gare
    (1, 3, '18:30:00'),   -- Chronopost -> Sannois
    (2, 1, '23:59:59'),   -- DPD        -> Cergy Gare
    (2, 2, '23:59:59'),   -- DPD        -> Pontoise
    (3, 2, '20:00:00');   -- Amazon     -> Pontoise

-- ---------------------------------------------------------------------
-- 9. CASIER (l'état est cohérent avec les dépôts et retraits ci-dessous)
-- ---------------------------------------------------------------------
INSERT INTO casier (id_consigne, numero_porte, taille, largeur_cm, hauteur_cm, etat_casier) VALUES
    (1,  1, 'S', 20, 10, 'libre'),          -- id 1 : colis retiré (dépôt 1)
    (1,  2, 'M', 40, 30, 'occupe'),         -- id 2 : dépôt 2
    (1,  3, 'L', 60, 50, 'libre'),          -- id 3
    (1, 12, 'M', 40, 30, 'libre'),          -- id 4 : casier utilisé par le serveur de test
    (2,  1, 'M', 40, 30, 'occupe'),         -- id 5 : dépôt 4
    (2,  2, 'L', 60, 50, 'occupe'),         -- id 6 : dépôt 5
    (3,  1, 'S', 20, 10, 'libre'),          -- id 7 : colis retiré (dépôt 3)
    (3,  2, 'M', 40, 30, 'hors_service');   -- id 8

-- ---------------------------------------------------------------------
-- 10. COLIS
-- ---------------------------------------------------------------------
INSERT INTO colis (id_destinataire, numero_suivi, code_pin_retrait, poids_kg) VALUES
    (1, 'EXP202610001', '482163', 1.20),   -- id 1
    (2, 'EXP202610002', '735924', 4.50),   -- id 2
    (3, 'CR202610003',  '196482', 0.80),   -- id 3
    (1, 'CR202611004',  '826315', 2.30),   -- id 4
    (2, 'EXP202611005', '591738', 8.00),   -- id 5
    (3, 'EXP202611006', '304817', 1.50),   -- id 6 : pas encore déposé (test de dépôt)
    (1, 'CR202611007',  '650492', 12.00);  -- id 7 : pas encore déposé, demande un casier L

-- ---------------------------------------------------------------------
-- 11. DEPOT
--     Le livreur appartient toujours à une société qui a accès à la consigne.
--     Dates relatives à aujourd'hui pour que le jeu reste jouable :
--       dépôts 1 à 3 : anciens, déjà expirés
--       dépôt 4      : expiré hier, jamais retiré (une tentative en échec)
--       dépôt 5      : en cours, retirable pendant encore 5 jours
-- ---------------------------------------------------------------------
INSERT INTO depot (id_colis, id_livreur, id_casier, date_depot, date_expiration) VALUES
    (1, 4, 1, CURRENT_TIMESTAMP - INTERVAL '40 days', CURRENT_TIMESTAMP - INTERVAL '33 days'),  -- id 1 : retiré
    (2, 5, 2, CURRENT_TIMESTAMP - INTERVAL '39 days', CURRENT_TIMESTAMP - INTERVAL '32 days'),  -- id 2 : expiré, jamais retiré
    (3, 4, 7, CURRENT_TIMESTAMP - INTERVAL '38 days', CURRENT_TIMESTAMP - INTERVAL '31 days'),  -- id 3 : retiré
    (4, 5, 5, CURRENT_TIMESTAMP - INTERVAL '8 days',  CURRENT_TIMESTAMP - INTERVAL '1 day'),    -- id 4 : expiré hier
    (5, 5, 6, CURRENT_TIMESTAMP - INTERVAL '2 days',  CURRENT_TIMESTAMP + INTERVAL '5 days');   -- id 5 : retirable

-- ---------------------------------------------------------------------
-- 12. RETRAIT
-- ---------------------------------------------------------------------
INSERT INTO retrait (id_depot, date_retrait, statut_retrait) VALUES
    (1, CURRENT_TIMESTAMP - INTERVAL '39 days', 'succes'),
    (3, CURRENT_TIMESTAMP - INTERVAL '37 days', 'succes'),
    (4, CURRENT_TIMESTAMP - INTERVAL '7 days',  'echec');
