<?php
// ---------------------------------------------------------------------
// Page de connexion du gestionnaire (question Q5)
// ---------------------------------------------------------------------
require_once __DIR__ . '/config.php';

if (isset($_SESSION['id_gestionnaire'])) {
    header('Location: index.php');
    exit;
}

$erreur = '';
$login  = trim($_POST['login'] ?? '');

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $mdp = $_POST['mdp'] ?? '';

    // Q5 : le login correspond-il à un compte d'un gestionnaire actif,
    //      et quel est son mot de passe haché ?
    $compte = ligne(
        'SELECT cw.mdp_hash, g.id_gestionnaire, g.role, u.nom, u.prenom
           FROM compte_web cw
           JOIN gestionnaire g ON g.id_gestionnaire = cw.id_gestionnaire
           JOIN utilisateur u  ON u.id_utilisateur  = g.id_gestionnaire
          WHERE cw.login = $1
            AND g.statut_actif = TRUE',
        [$login]
    );

    // Même message que le login soit inconnu ou le mot de passe faux
    if ($compte && password_verify($mdp, $compte['mdp_hash'])) {
        session_regenerate_id(true);
        $_SESSION['id_gestionnaire'] = $compte['id_gestionnaire'];
        $_SESSION['role']            = $compte['role'];
        $_SESSION['nom']             = $compte['nom'];
        $_SESSION['prenom']          = $compte['prenom'];
        header('Location: index.php');
        exit;
    }
    $erreur = 'Identifiant ou mot de passe incorrect.';
}
?>
<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>Connexion - ColiBox</title>
    <link rel="stylesheet" href="style.css">
</head>
<body class="page-login">
<form method="post" class="carte-login">
    <h1>ColiBox</h1>
    <p class="sous-titre">Espace gestionnaire</p>

    <?php if ($erreur): ?>
        <p class="message erreur"><?= e($erreur) ?></p>
    <?php endif; ?>

    <label for="login">Identifiant</label>
    <input type="text" id="login" name="login" value="<?= e($login) ?>" required autofocus>

    <label for="mdp">Mot de passe</label>
    <input type="password" id="mdp" name="mdp" required>

    <button type="submit">Se connecter</button>
</form>
</body>
</html>
