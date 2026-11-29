<?php
// ---------------------------------------------------------------------
// ColiBox - Connexion à la base PostgreSQL (même base que le serveur Java)
// Les identifiants ne sont pas écrits dans le code : ils sont lus dans
// colibox.ini, à créer à partir de colibox.ini.exemple. Ce fichier contient
// un mot de passe : il n'est pas rendu avec le projet.
// ---------------------------------------------------------------------
$fichier_config = __DIR__ . '/colibox.ini';
$config = is_readable($fichier_config) ? parse_ini_file($fichier_config) : false;
if ($config === false
    || !isset($config['hote'], $config['port'], $config['base'], $config['utilisateur'], $config['mot_de_passe'])) {
    http_response_code(500);
    exit('Configuration manquante : copiez colibox.ini.exemple en colibox.ini et renseignez vos identifiants.');
}
define('DB_HOST', $config['hote']);
define('DB_PORT', $config['port']);
define('DB_NAME', $config['base']);
define('DB_USER', $config['utilisateur']);
define('DB_PASS', $config['mot_de_passe']);

session_start();

// ---------------------------------------------------------------------
// Accès à la base avec l'extension pgsql de PHP
// ---------------------------------------------------------------------

// Connexion unique à la base, réutilisée par toutes les pages
function bdd()
{
    static $connexion = null;
    if ($connexion === null) {
        $infos = sprintf(
            "host='%s' port='%s' dbname='%s' user='%s' password='%s'",
            addslashes(DB_HOST), addslashes(DB_PORT), addslashes(DB_NAME),
            addslashes(DB_USER), addslashes(DB_PASS)
        );
        $connexion = pg_connect($infos);
        if ($connexion === false) {
            http_response_code(500);
            exit('Connexion à la base de données impossible.');
        }
    }
    return $connexion;
}

// Exécute une requête préparée : les paramètres sont envoyés à part
// ($1, $2...) et ne sont jamais collés dans le texte SQL (protection
// contre l'injection SQL).
function executer_sql(string $sql, array $parametres = [])
{
    $resultat = pg_query_params(bdd(), $sql, $parametres);
    if ($resultat === false) {
        http_response_code(500);
        exit('Erreur SQL : ' . e(pg_last_error(bdd())));
    }
    return $resultat;
}

// SELECT : renvoie toutes les lignes (tableau associatif).
// Les colonnes booléennes ('t' / 'f' dans PostgreSQL) sont converties en true / false.
function requete(string $sql, array $parametres = []): array
{
    $resultat = executer_sql($sql, $parametres);

    $colonnes_booleennes = [];
    for ($i = 0; $i < pg_num_fields($resultat); $i++) {
        if (pg_field_type($resultat, $i) === 'bool') {
            $colonnes_booleennes[] = pg_field_name($resultat, $i);
        }
    }

    $lignes = [];
    while ($ligne = pg_fetch_assoc($resultat)) {
        foreach ($colonnes_booleennes as $colonne) {
            $ligne[$colonne] = ($ligne[$colonne] === 't');
        }
        $lignes[] = $ligne;
    }
    return $lignes;
}

// SELECT d'une seule ligne : renvoie la ligne, ou null si aucun résultat
function ligne(string $sql, array $parametres = []): ?array
{
    $lignes = requete($sql, $parametres);
    return $lignes[0] ?? null;
}

// INSERT / UPDATE / DELETE : renvoie le nombre de lignes modifiées
function modifier(string $sql, array $parametres = []): int
{
    return pg_affected_rows(executer_sql($sql, $parametres));
}

// Échappe un texte avant de l'afficher dans la page (protection XSS)
function e($texte): string
{
    return htmlspecialchars((string) $texte, ENT_QUOTES, 'UTF-8');
}

// Formate un TIMESTAMP PostgreSQL en jj/mm/aaaa hh:mm
function date_fr($timestamp): string
{
    return $timestamp ? date('d/m/Y H:i', strtotime($timestamp)) : '';
}
