-- ============================================================
--  ColiBox : requêtes SELECT (Q1 à Q10)
--  SGBD : PostgreSQL
--
--  Les valeurs d'exemple correspondent au jeu de données livré
--  avec le projet (colibox_insert.sql), afin que chaque requête
--  renvoie un résultat non vide lors de la démonstration.
-- ============================================================


-- ============================================================
--  SERVEUR APPLICATIF — opération de DÉPÔT
-- ============================================================

-- Q1. Le livreur est-il actif, et sa société a-t-elle le droit de déposer
--     dans cette consigne à cette heure-ci ?
--     Le LEFT JOIN sur « acceder » permet de distinguer un livreur inconnu
--     (aucune ligne) d'un livreur dont la société n'a pas l'autorisation
--     (horaire_limite à NULL).

SELECT l.id_livreur,
       l.matricule_pro,
       l.statut_actif,
       c.id_consigne,
       c.en_service,
       a.horaire_limite
FROM livreur l
JOIN consigne c
    ON c.code_consigne = 'CONSIGNE_001'
LEFT JOIN acceder a
    ON a.id_societe = l.id_societe
   AND a.id_consigne = c.id_consigne
WHERE l.matricule_pro = 'LIV-0004';


-- Q2. Le colis existe-t-il, et n'a-t-il pas déjà été déposé ?
--     La sous-requête EXISTS évite de ramener les lignes de « depot ».

SELECT co.id_colis,
       co.numero_suivi,
       co.poids_kg,
       u.nom,
       u.prenom,
       EXISTS (SELECT 1 FROM depot d WHERE d.id_colis = co.id_colis) AS deja_depose
FROM colis co
JOIN destinataire de
    ON de.id_destinataire = co.id_destinataire
JOIN utilisateur u
    ON u.id_utilisateur = de.id_destinataire
WHERE co.numero_suivi = 'EXP202611006';


-- Q3. Quels casiers libres peuvent accueillir ce colis dans cette consigne ?
--     Un colis de 1,5 kg accepte un casier S, M ou L ; le plus petit
--     casier adapté est présenté en premier.

SELECT ca.id_casier,
       ca.numero_porte,
       ca.taille,
       ca.largeur_cm,
       ca.hauteur_cm
FROM casier ca
JOIN consigne c
    ON c.id_consigne = ca.id_consigne
WHERE c.code_consigne = 'CONSIGNE_001'
  AND ca.etat_casier = 'libre'
  AND ca.taille IN ('S', 'M', 'L')
ORDER BY CASE ca.taille WHEN 'S' THEN 1 WHEN 'M' THEN 2 ELSE 3 END,
         ca.numero_porte;


-- ============================================================
--  SERVEUR APPLICATIF — opération de RETRAIT
-- ============================================================

-- Q4. Ce code de retrait correspond-il à un colis encore présent
--     dans cette consigne, non expiré et jamais retiré ?
--     Requête imbriquée : NOT EXISTS sur les retraits réussis.

SELECT d.id_depot,
       co.numero_suivi,
       ca.numero_porte,
       d.date_expiration
FROM colis co
JOIN depot d
    ON d.id_colis = co.id_colis
JOIN casier ca
    ON ca.id_casier = d.id_casier
JOIN consigne c
    ON c.id_consigne = ca.id_consigne
WHERE co.code_pin_retrait = '591738'
  AND c.code_consigne = 'CONSIGNE_002'
  AND d.date_expiration > CURRENT_TIMESTAMP
  AND NOT EXISTS (
      SELECT 1
      FROM retrait r
      WHERE r.id_depot = d.id_depot
        AND r.statut_retrait = 'succes'
  );


-- ============================================================
--  SERVEUR WEB — interface du gestionnaire
-- ============================================================

-- Q5. Authentification : retrouver le compte et vérifier que le
--     gestionnaire associé est toujours en activité.
--     mdp_hash ne sort jamais du serveur : il sert à la vérification bcrypt.

SELECT cw.id_compte,
       cw.login,
       cw.mdp_hash,
       g.id_gestionnaire,
       g.role
FROM compte_web cw
JOIN gestionnaire g
    ON g.id_gestionnaire = cw.id_gestionnaire
WHERE cw.login = 'john.admin'
  AND g.statut_actif = TRUE;


-- Q6. Quels colis sont actuellement dans les consignes, en attente de retrait ?
--     Un colis expiré reste visible tant qu'il n'a pas été repris.

SELECT co.numero_suivi,
       u.nom,
       u.prenom,
       c.nom_lieu,
       ca.numero_porte,
       d.date_depot,
       d.date_expiration,
       d.date_expiration < CURRENT_TIMESTAMP AS expire
FROM depot d
JOIN colis co
    ON co.id_colis = d.id_colis
JOIN destinataire de
    ON de.id_destinataire = co.id_destinataire
JOIN utilisateur u
    ON u.id_utilisateur = de.id_destinataire
JOIN casier ca
    ON ca.id_casier = d.id_casier
JOIN consigne c
    ON c.id_consigne = ca.id_consigne
WHERE NOT EXISTS (
    SELECT 1
    FROM retrait r
    WHERE r.id_depot = d.id_depot
      AND r.statut_retrait = 'succes'
)
ORDER BY d.date_depot;


-- Q7. Historique complet d'un colis : son dépôt et toutes les tentatives
--     de retrait, réussies comme échouées.
--     LEFT JOIN : le dépôt reste visible même si aucun retrait n'a eu lieu.

SELECT co.numero_suivi,
       d.id_depot,
       d.date_depot,
       d.date_expiration,
       r.id_retrait,
       r.date_retrait,
       r.statut_retrait
FROM colis co
JOIN depot d
    ON d.id_colis = co.id_colis
LEFT JOIN retrait r
    ON r.id_depot = d.id_depot
WHERE co.numero_suivi = 'CR202611004'
ORDER BY d.date_depot, r.date_retrait;


-- Q8. Taux d'occupation de chaque consigne.
--     Agrégats et GROUP BY : nombre de casiers par état, et part occupée.

SELECT c.code_consigne,
       c.nom_lieu,
       COUNT(ca.id_casier)                                        AS total_casiers,
       COUNT(*) FILTER (WHERE ca.etat_casier = 'libre')           AS libres,
       COUNT(*) FILTER (WHERE ca.etat_casier = 'occupe')          AS occupes,
       COUNT(*) FILTER (WHERE ca.etat_casier = 'hors_service')    AS hors_service,
       ROUND(100.0 * COUNT(*) FILTER (WHERE ca.etat_casier = 'occupe')
             / NULLIF(COUNT(ca.id_casier), 0), 1)                 AS taux_occupation
FROM consigne c
LEFT JOIN casier ca
    ON ca.id_consigne = c.id_consigne
GROUP BY c.id_consigne, c.code_consigne, c.nom_lieu
ORDER BY c.code_consigne;


-- Q9. Quels colis ont dépassé leur date de garde sans avoir été repris ?
--     Ce sont ceux que le gestionnaire doit retourner au transporteur.

SELECT co.numero_suivi,
       c.nom_lieu,
       ca.numero_porte,
       d.date_expiration,
       CURRENT_DATE - d.date_expiration::date AS jours_de_retard
FROM depot d
JOIN colis co
    ON co.id_colis = d.id_colis
JOIN casier ca
    ON ca.id_casier = d.id_casier
JOIN consigne c
    ON c.id_consigne = ca.id_consigne
WHERE d.date_expiration < CURRENT_TIMESTAMP
  AND NOT EXISTS (
      SELECT 1
      FROM retrait r
      WHERE r.id_depot = d.id_depot
        AND r.statut_retrait = 'succes'
  )
ORDER BY d.date_expiration;


-- Q10. Journal des retraits : qui a repris quoi, et quand.
--      Le destinataire se retrouve par retrait -> depot -> colis -> destinataire,
--      la table « retrait » ne le stocke pas.

SELECT r.id_retrait,
       r.date_retrait,
       r.statut_retrait,
       co.numero_suivi,
       u.nom,
       u.prenom,
       c.nom_lieu
FROM retrait r
JOIN depot d
    ON d.id_depot = r.id_depot
JOIN colis co
    ON co.id_colis = d.id_colis
JOIN destinataire de
    ON de.id_destinataire = co.id_destinataire
JOIN utilisateur u
    ON u.id_utilisateur = de.id_destinataire
JOIN casier ca
    ON ca.id_casier = d.id_casier
JOIN consigne c
    ON c.id_consigne = ca.id_consigne
ORDER BY r.date_retrait DESC;
