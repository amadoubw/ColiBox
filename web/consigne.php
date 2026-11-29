<?php
// ---------------------------------------------------------------------
// Casiers d'une consigne (Q9)
// Action : mettre un casier hors service ou le remettre en service s'il est vide (O7)
// ---------------------------------------------------------------------
require_once __DIR__ . '/auth.php';
require_once __DIR__ . '/layout.php';

$id_consigne = (int) ($_GET['id'] ?? 0);
$message = '';

// O7 : un casier libre peut passer hors service, un casier hors service redevient libre.
//      Un casier occupé n'est jamais modifié (condition sur l'état actuel).
if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    verifier_action();
    if ($_POST['action'] === 'hors_service') {
        $sql = "UPDATE casier SET etat_casier = 'hors_service'
                 WHERE id_casier = $1 AND etat_casier = 'libre'";
    } else {
        $sql = "UPDATE casier SET etat_casier = 'libre'
                 WHERE id_casier = $1 AND etat_casier = 'hors_service'";
    }
    $message = modifier($sql, [(int) $_POST['id_casier']]) === 1
        ? 'Casier mis à jour.'
        : 'Le casier a changé d\'état entre-temps, aucune modification.';
}

$consigne = ligne('SELECT code_consigne, nom_lieu FROM consigne WHERE id_consigne = $1', [$id_consigne]);

if (!$consigne) {
    http_response_code(404);
    exit('Consigne introuvable.');
}

// Q9 : casiers de la consigne avec numéro de porte, taille, dimensions et état
$casiers = requete(
    'SELECT id_casier, numero_porte, taille, largeur_cm, hauteur_cm, etat_casier
       FROM casier
      WHERE id_consigne = $1
      ORDER BY numero_porte',
    [$id_consigne]
);

$couleurs = ['libre' => 'vert', 'occupe' => 'orange', 'hors_service' => 'rouge'];
$libelles = ['libre' => 'Libre', 'occupe' => 'Occupé', 'hors_service' => 'Hors service'];

haut_de_page($consigne['code_consigne'] . ' - ' . $consigne['nom_lieu'], 'index.php');
?>

<p><a href="index.php">&larr; Retour aux consignes</a></p>

<?php if ($message): ?>
    <p class="message succes"><?= e($message) ?></p>
<?php endif; ?>

<?php if (!$casiers): ?>
    <p>Aucun casier dans cette consigne.</p>
<?php else: ?>
<table>
    <thead>
        <tr>
            <th class="nombre">Porte</th>
            <th>Taille</th>
            <th class="nombre">Largeur (cm)</th>
            <th class="nombre">Hauteur (cm)</th>
            <th>État</th>
            <th></th>
        </tr>
    </thead>
    <tbody>
    <?php foreach ($casiers as $ca): ?>
        <tr>
            <td class="nombre"><?= (int) $ca['numero_porte'] ?></td>
            <td><?= e($ca['taille']) ?></td>
            <td class="nombre"><?= e($ca['largeur_cm']) ?></td>
            <td class="nombre"><?= e($ca['hauteur_cm']) ?></td>
            <td><span class="badge <?= $couleurs[$ca['etat_casier']] ?>"><?= $libelles[$ca['etat_casier']] ?></span></td>
            <td>
                <?php if (peut_modifier() && $ca['etat_casier'] !== 'occupe'): ?>
                <form method="post">
                    <input type="hidden" name="jeton" value="<?= e($_SESSION['jeton']) ?>">
                    <input type="hidden" name="id_casier" value="<?= (int) $ca['id_casier'] ?>">
                    <?php if ($ca['etat_casier'] === 'libre'): ?>
                        <input type="hidden" name="action" value="hors_service">
                        <button type="submit" class="petit">Mettre hors service</button>
                    <?php else: ?>
                        <input type="hidden" name="action" value="remettre">
                        <button type="submit" class="petit">Remettre en service</button>
                    <?php endif; ?>
                </form>
                <?php endif; ?>
            </td>
        </tr>
    <?php endforeach; ?>
    </tbody>
</table>
<?php endif; ?>

<?php bas_de_page(); ?>
