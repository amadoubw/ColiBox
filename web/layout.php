<?php
// ---------------------------------------------------------------------
// En-tête et pied de page communs à toutes les pages connectées
// ---------------------------------------------------------------------

function haut_de_page(string $titre, string $page_active): void
{
    $liens = [
        'index.php'    => 'Consignes',
        'colis.php'    => 'Colis présents',
        'historique.php' => 'Historique d\'un colis',
        'retraits.php' => 'Retraits',
    ];
    ?>
<!DOCTYPE html>
<html lang="fr">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title><?= e($titre) ?> - ColiBox</title>
    <link rel="stylesheet" href="style.css">
</head>
<body>
<header class="barre">
    <span class="logo">ColiBox <small>gestion</small></span>
    <nav>
        <?php foreach ($liens as $url => $libelle): ?>
            <a href="<?= $url ?>" class="<?= $url === $page_active ? 'actif' : '' ?>"><?= e($libelle) ?></a>
        <?php endforeach; ?>
    </nav>
    <span class="utilisateur">
        <?= e($_SESSION['prenom'] . ' ' . $_SESSION['nom']) ?>
        <span class="role"><?= e($_SESSION['role']) ?></span>
        <a href="logout.php">Déconnexion</a>
    </span>
</header>
<main>
    <h1><?= e($titre) ?></h1>
    <?php
}

function bas_de_page(): void
{
    ?>
</main>
</body>
</html>
    <?php
}
