<?php
// ---------------------------------------------------------------------
// Colis présents dans les consignes (Q6)
// Filtre « expirés » : colis non retirés après leur date d'expiration (Q10)
// ---------------------------------------------------------------------
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/layout.php';

$expires_seulement = isset($_GET['filtre']) && $_GET['filtre'] === 'expires';

// Q6 : un colis est présent si son dépôt n'a aucun retrait réussi
$sql = "SELECT co.numero_suivi, u.nom, u.prenom, cs.code_consigne, cs.nom_lieu,
               ca.numero_porte, d.date_depot, d.date_expiration,
               d.date_expiration < CURRENT_TIMESTAMP AS expire
          FROM depot d
          JOIN colis co       ON co.id_colis       = d.id_colis
          JOIN utilisateur u  ON u.id_utilisateur  = co.id_destinataire
          JOIN casier ca      ON ca.id_casier      = d.id_casier
          JOIN consigne cs    ON cs.id_consigne    = ca.id_consigne
         WHERE NOT EXISTS (SELECT *
                             FROM retrait r
                            WHERE r.id_depot = d.id_depot
                              AND r.statut_retrait = 'succes')";

// Q10 : on ne garde que les colis dont la date d'expiration est dépassée
if ($expires_seulement) {
    $sql .= ' AND d.date_expiration < CURRENT_TIMESTAMP';
}
$sql .= ' ORDER BY d.date_expiration';

$colis = requete($sql);

haut_de_page($expires_seulement ? 'Colis expirés non retirés' : 'Colis présents', 'colis.php');
?>

<p class="filtres">
    <a href="colis.php" class="<?= $expires_seulement ? '' : 'actif' ?>">Tous les colis présents</a>
    <a href="colis.php?filtre=expires" class="<?= $expires_seulement ? 'actif' : '' ?>">Expirés seulement</a>
</p>

<?php if (!$colis): ?>
    <p>Aucun colis.</p>
<?php else: ?>
<table>
    <thead>
        <tr>
            <th>N° de suivi</th>
            <th>Destinataire</th>
            <th>Consigne</th>
            <th class="nombre">Porte</th>
            <th>Déposé le</th>
            <th>Expire le</th>
        </tr>
    </thead>
    <tbody>
    <?php foreach ($colis as $c): ?>
        <tr class="<?= $c['expire'] ? 'alerte' : '' ?>">
            <td><a href="historique.php?suivi=<?= urlencode($c['numero_suivi']) ?>"><?= e($c['numero_suivi']) ?></a></td>
            <td><?= e($c['prenom'] . ' ' . $c['nom']) ?></td>
            <td><?= e($c['code_consigne'] . ' - ' . $c['nom_lieu']) ?></td>
            <td class="nombre"><?= (int) $c['numero_porte'] ?></td>
            <td><?= date_fr($c['date_depot']) ?></td>
            <td>
                <?= date_fr($c['date_expiration']) ?>
                <?php if ($c['expire']): ?><span class="badge rouge">Expiré</span><?php endif; ?>
            </td>
        </tr>
    <?php endforeach; ?>
    </tbody>
</table>
<?php endif; ?>

<?php bas_de_page(); ?>
