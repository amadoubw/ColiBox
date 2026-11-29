<?php
// ---------------------------------------------------------------------
// Historique des retraits (Q11)
// ---------------------------------------------------------------------
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/layout.php';

// Q11 : retraits avec date, statut, numéro de suivi et destinataire
$retraits = requete(
    'SELECT r.date_retrait, r.statut_retrait, co.numero_suivi, u.nom, u.prenom, cs.code_consigne
       FROM retrait r
       JOIN depot d        ON d.id_depot        = r.id_depot
       JOIN colis co       ON co.id_colis       = d.id_colis
       JOIN utilisateur u  ON u.id_utilisateur  = co.id_destinataire
       JOIN casier ca      ON ca.id_casier      = d.id_casier
       JOIN consigne cs    ON cs.id_consigne    = ca.id_consigne
      ORDER BY r.date_retrait DESC'
);

haut_de_page('Historique des retraits', 'retraits.php');
?>

<?php if (!$retraits): ?>
    <p>Aucun retrait enregistré.</p>
<?php else: ?>
<table>
    <thead>
        <tr>
            <th>Date</th>
            <th>Statut</th>
            <th>N° de suivi</th>
            <th>Destinataire</th>
            <th>Consigne</th>
        </tr>
    </thead>
    <tbody>
    <?php foreach ($retraits as $r): ?>
        <tr>
            <td><?= date_fr($r['date_retrait']) ?></td>
            <td>
                <span class="badge <?= $r['statut_retrait'] === 'succes' ? 'vert' : 'rouge' ?>">
                    <?= $r['statut_retrait'] === 'succes' ? 'Réussi' : 'Échoué' ?>
                </span>
            </td>
            <td><a href="historique.php?suivi=<?= urlencode($r['numero_suivi']) ?>"><?= e($r['numero_suivi']) ?></a></td>
            <td><?= e($r['prenom'] . ' ' . $r['nom']) ?></td>
            <td><?= e($r['code_consigne']) ?></td>
        </tr>
    <?php endforeach; ?>
    </tbody>
</table>
<?php endif; ?>

<?php bas_de_page(); ?>
