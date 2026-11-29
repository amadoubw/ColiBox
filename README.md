# ColiBox — SAE BD & Réseau, L3 informatique 2026-2027

Système de consignes automatiques pour colis : une **borne** (client Python) dialogue en TCP
avec un **serveur applicatif** (Java) selon un protocole propre ; les deux enregistrent les dépôts
et les retraits dans une base **PostgreSQL**, que les gestionnaires consultent depuis un
**site web PHP**.

Équipe : Amadou Bawol, Abdoulaye Diagne, Mohamed El Houdaigui — encadrant : Marc Lemaire.

![Architecture](docs/architecture.png)

```
Borne (client/Client.py) ──TCP, port 4000──▶ Serveur (serveur/ServeurColiBox.java) ──JDBC──▶ PostgreSQL
Navigateur ──HTTP──▶ Site PHP (web/) ──pgsql──────────────────────────────────────────────────┘
```

## Contenu

| Dossier / fichier | Rôle |
|---|---|
| `bdd/colibox_ddl.sql` | Création des 12 tables et de leurs contraintes |
| `bdd/colibox_insert.sql` | Jeu de données initial (dates relatives au jour du chargement) |
| `bdd/colibox_requetes_select.sql` | Les 11 requêtes SELECT (Q1 à Q11) du rapport |
| `serveur/ServeurColiBox.java` | Serveur applicatif, port 4000, une connexion par borne (threads) |
| `serveur/colibox.properties.exemple` | Modèle de configuration de la connexion à la base |
| `client/Client.py` | Borne simulée (menu dépôt / retrait) |
| `web/` | Interface gestionnaire en PHP (connexion, consignes, casiers, colis, retraits) |
| `web/colibox.ini.exemple` | Modèle de configuration de la connexion à la base |

Aucun mot de passe n'est écrit dans le code : le serveur lit `colibox.properties`, le site lit
`colibox.ini`. Ces deux fichiers sont à créer à partir des modèles et ne sont pas fournis.

## Prérequis

PostgreSQL, Java 11 ou plus, Python 3, PHP 8 avec l'extension `pgsql`.

## Mise en route

### 1. Base de données

```
psql -h localhost -U postgres -c "CREATE DATABASE colibox"
psql -h localhost -U postgres -d colibox -f bdd/colibox_ddl.sql
psql -h localhost -U postgres -d colibox -f bdd/colibox_insert.sql
psql -h localhost -U postgres -d colibox -f bdd/colibox_requetes_select.sql   # vérification
```

Le script DDL supprime puis recrée les tables : il peut être relancé pour revenir à l'état initial.

### 2. Serveur applicatif (Java)

Télécharger le pilote JDBC `postgresql-42.7.4.jar` sur https://jdbc.postgresql.org et le mettre dans `serveur/`.

```
cd serveur
cp colibox.properties.exemple colibox.properties     # puis y mettre le mot de passe
javac -cp postgresql-42.7.4.jar ServeurColiBox.java
java -cp postgresql-42.7.4.jar:. ServeurColiBox      # Windows : -cp postgresql-42.7.4.jar;.
```

Le serveur affiche `Serveur ColiBox démarré sur le port 4000`. Au démarrage, il libère les casiers
restés réservés après un arrêt brutal.

### 3. Borne (Python)

```
cd client
python3 Client.py          # Windows : py Client.py
```

La borne s'identifie sur `CONSIGNE_001` (constante `CODE_CONSIGNE` en haut du fichier).

### 4. Site web (PHP)

```
cd web
cp colibox.ini.exemple colibox.ini                  # puis y mettre le mot de passe
php -S localhost:8000
```

Puis ouvrir http://localhost:8000/login.php.

## Données de démonstration

| Usage | Valeur |
|---|---|
| Compte web administrateur | `john.admin` / `ColiBox2026!` |
| Compte web superviseur | `sarah.superviseur` / `ColiBox2026!` |
| Compte web désactivé (refusé) | `emma.operateur` |
| Livreur actif (Chronopost) | matricule `LIV-0004` |
| Livreur désactivé | matricule `LIV-0006` |
| Colis à déposer (1,5 kg → casier S) | `EXP202611006` (code de retrait `304817`) |
| Colis à déposer (12 kg → casier L) | `CR202611007` |
| Colis à retirer sur `CONSIGNE_002` | code `591738` |
| Colis expiré | code `735924` sur `CONSIGNE_001` |
| Consigne hors service | `CONSIGNE_004` |

## Protocole borne ↔ serveur (résumé)

Une commande par ligne, réponses sur une ligne. 

| Borne envoie | Serveur répond |
|---|---|
| *(connexion)* | `BIENVENUE ColiBox` |
| `IDENTIFIER <code_consigne>` | `IDENTIFICATION_OK <code>` |
| `DEPOSER <numero_suivi> <matricule>` | `OUVRIR_CASIER <porte> <OP-n>` |
| `CONFIRMER_DEPOT <OP-n>` | `DEPOT_OK <OP-n>` |
| `RETIRER <code_pin>` | `OUVRIR_CASIER <porte> <OP-n>` |
| `CONFIRMER_RETRAIT <OP-n>` | `RETRAIT_OK <OP-n>` |
| `QUITTER` | `AU_REVOIR` |

En cas de refus, le serveur répond `ERREUR <MOTIF>` (par exemple `NON_IDENTIFIE`,
`LIVREUR_INACTIF`, `COLIS_INCONNU`, `AUCUN_CASIER_LIBRE`, `CODE_INVALIDE`, `CODE_EXPIRE`,
`SERVICE_INDISPONIBLE`). Le protocole se teste aussi à la main avec `nc localhost 4000`.
