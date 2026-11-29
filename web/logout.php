<?php
// Déconnexion : on vide et détruit la session
require_once __DIR__ . '/config.php';

$_SESSION = [];
session_destroy();
header('Location: login.php');
exit;
