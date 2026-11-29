<?php
// ---------------------------------------------------------------------
// À inclure en haut de chaque page protégée.
// Redirige vers la page de connexion si le gestionnaire n'est pas connecté.
// ---------------------------------------------------------------------
require_once __DIR__ . '/config.php';

if (!isset($_SESSION['id_gestionnaire'])) {
    header('Location: login.php');
    exit;
}

// Seuls l'administrateur et le superviseur peuvent modifier les données.
// L'opérateur consulte seulement.
function peut_modifier(): bool
{
    return in_array($_SESSION['role'], ['administrateur', 'superviseur'], true);
}

// Jeton contre les envois de formulaire depuis un autre site (CSRF)
if (empty($_SESSION['jeton'])) {
    $_SESSION['jeton'] = bin2hex(random_bytes(16));
}

function verifier_action(): void
{
    if (!peut_modifier()
        || !isset($_POST['jeton'])
        || !hash_equals($_SESSION['jeton'], $_POST['jeton'])) {
        http_response_code(403);
        exit('Action non autorisée.');
    }
}
