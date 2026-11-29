<?php
// ---------------------------------------------------------------------
// Historique d'un colis : son dépôt et ses éventuels retraits (Q7)
// ---------------------------------------------------------------------
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/layout.php';

$suivi   = trim($_GET['suivi'] ?? '');
$depot   = null;
$retraits = [];

if ($suivi !== '') {
    // Q7 (1/2) : le dépôt du colis
    $depot = ligne(
        "SELECT co.numero_suivi, co.poids_kg, u.nom, u.prenom,
                cs.code_consigne, cs.nom_lieu, ca.numero_porte,
                d.id_depot, d.date_depot, d.date_expiration,
                ul.nom AS nom_livreur, ul.prenom AS prenom_livreur, s.nom_societe
           FROM colis co
           JOIN utilisateur u        ON u.id_utilisateur  = co.id_destinataire
           JOIN depot d              ON d.id_colis        = co.id_colis
           JOIN casier ca            ON ca.id_casier      = d.id_casier
           JOIN consigne cs          ON cs.id_consigne    = ca.id_consigne
           JOIN livreur l            ON l.id_livreur      = d.id_livreur
           JOIN utilisateur ul       ON ul.id_utilisateur = l.id_livreur
           JOIN societe_livraison s  ON s.id_societe      = l.id_societe
          WHERE co.numero_suivi = \$1",
        [$suivi]
    );

    // Q7 (2/2) : ses retraits, du plus ancien au plus récent
    if ($depot) {
        $retraits = requete(
            'SELECT date_retrait, statut_retrait
               FROM retrait
              WHERE id_depot = $1
              ORDER BY date_retrait',
            [$depot['id_depot']]
        );
    }
}

haut_de_page('Historique d\'un colis', 'historique.php');
?>

<form method="get" class="recherche">
    <label for="suivi">Numéro de suivi</label>
    <input type="text" id="suivi" name="suivi" value="<?= e($suivi) ?>" placeholder="ex. EXP202610001" required>
    <button type="submit">Rechercher</button>
</form>

<?php if ($suivi !== '' && !$depot): ?>
    <p class="message erreur">Aucun dépôt trouvé pour le colis <?= e($suivi) ?>.</p>
<?php elseif ($depot): ?>
    <ol class="chronologie">
        <li>
            <strong><?= date_fr($depot['date_depot']) ?> - Dépôt</strong><br>
            Colis <?= e($depot['numero_suivi']) ?> (<?= e($depot['poids_kg']) ?> kg)
            pour <?= e($depot['prenom'] . ' ' . $depot['nom']) ?>,
            déposé par <?= e($depot['prenom_livreur'] . ' ' . $depot['nom_livreur']) ?> (<?= e($depot['nom_societe']) ?>)
            dans la porte <?= (int) $depot['numero_porte'] ?> de <?= e($depot['code_consigne'] . ' - ' . $depot['nom_lieu']) ?>.
            Expiration : <?= date_fr($depot['date_expiration']) ?>.
        </li>
        <?php foreach ($retraits as $r): ?>
            <li class="<?= $r['statut_retrait'] === 'succes' ? 'ok' : 'ko' ?>">
                <strong><?= date_fr($r['date_retrait']) ?> - Retrait <?= $r['statut_retrait'] === 'succes' ? 'réussi' : 'échoué' ?></strong>
            </li>
        <?php endforeach; ?>
        <?php if (!$retraits): ?>
            <li class="attente"><strong>Aucun retrait pour l'instant</strong></li>
        <?php endif; ?>
    </ol>
<?php endif; ?>

<?php bas_de_page(); ?>
