import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.net.ServerSocket;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.Locale;
import java.util.Properties;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Serveur applicatif ColiBox.
 * Écoute sur le port 4000, traite chaque borne dans son propre thread
 * et enregistre les dépôts et les retraits dans la base PostgreSQL.
 *
 * Les paramètres de connexion sont lus dans le fichier colibox.properties
 * placé à côté du programme (voir colibox.properties.exemple).
 * Ce fichier ne doit pas être rendu avec le projet.
 *
 * Compilation : javac -cp postgresql-42.7.4.jar ServeurColiBox.java
 * Lancement   : java -cp postgresql-42.7.4.jar:. ServeurColiBox      (Linux / macOS)
 *               java -cp postgresql-42.7.4.jar;. ServeurColiBox      (Windows)
 */
public class ServeurColiBox {

    private static final int PORT = 4000;

    // Fichier de configuration : aucun identifiant n'est écrit dans le code
    private static final String FICHIER_CONFIG = "colibox.properties";

    private static String urlBdd;
    private static String utilisateurBdd;
    private static String motDePasseBdd;

    // Durée pendant laquelle un colis reste disponible dans la consigne
    private static final int DUREE_GARDE_JOURS = 7;

    // Partagés entre les threads : un compteur atomique garantit que deux
    // bornes servies en même temps n'obtiennent jamais le même numéro.
    private static final AtomicInteger prochainNumeroOperation = new AtomicInteger(1);
    private static final AtomicInteger prochainNumeroConnexion = new AtomicInteger(1);

    /** Opération ouverte (casier ouvert) en attente de confirmation par la borne. */
    private static class OperationEnAttente {
        private final String type;          // "DEPOT" ou "RETRAIT"
        private final String identifiant;   // ex. OP-3
        private final int idCasier;
        private final int idColis;          // dépôt uniquement
        private final int idLivreur;        // dépôt uniquement
        private final int idDepot;          // retrait uniquement

        private OperationEnAttente(String type, int idCasier, int idColis, int idLivreur, int idDepot) {
            this.type = type;
            this.identifiant = "OP-" + prochainNumeroOperation.getAndIncrement();
            this.idCasier = idCasier;
            this.idColis = idColis;
            this.idLivreur = idLivreur;
            this.idDepot = idDepot;
        }
    }

    /** État de la session d'une borne. */
    private static class Session {
        private int idConsigne = 0;              // 0 = borne pas encore identifiée
        private OperationEnAttente operation = null;
    }

    public static void main(String[] args) {
        try {
            chargerConfiguration();
        } catch (IOException e) {
            System.err.println("Configuration illisible (" + FICHIER_CONFIG + ") : " + e.getMessage());
            System.err.println("Copiez colibox.properties.exemple en " + FICHIER_CONFIG
                             + " et renseignez vos identifiants.");
            return;
        }

        // Au démarrage, on remet en état les casiers laissés « occupés »
        // par un arrêt brutal du serveur alors qu'aucun dépôt n'avait été validé.
        libererCasiersFantomes();

        System.out.println("Serveur ColiBox démarré sur le port " + PORT);
        System.out.println("En attente de connexions...");

        try (ServerSocket serveur = new ServerSocket(PORT)) {
            while (true) {
                Socket client = serveur.accept();
                int numero = prochainNumeroConnexion.getAndIncrement();

                // Chaque borne est servie dans son propre thread : une borne
                // qui réfléchit n'empêche plus les autres d'être servies.
                Thread fil = new Thread(() -> gererClient(client, numero), "borne-" + numero);
                fil.start();
            }
        } catch (IOException e) {
            System.err.println("Erreur serveur : " + e.getMessage());
        }
    }

    /** Lit l'URL, l'utilisateur et le mot de passe de la base dans le fichier de configuration. */
    private static void chargerConfiguration() throws IOException {
        Properties config = new Properties();
        try (InputStream flux = new FileInputStream(FICHIER_CONFIG)) {
            config.load(flux);
        }
        urlBdd = config.getProperty("bdd.url");
        utilisateurBdd = config.getProperty("bdd.utilisateur");
        motDePasseBdd = config.getProperty("bdd.motdepasse");
        if (urlBdd == null || utilisateurBdd == null || motDePasseBdd == null) {
            throw new IOException("il manque bdd.url, bdd.utilisateur ou bdd.motdepasse");
        }
    }

    /**
     * Un casier marqué « occupé » sans dépôt en cours est une trace d'arrêt brutal :
     * le casier avait été réservé mais le dépôt n'a jamais été confirmé. On le libère.
     */
    private static void libererCasiersFantomes() {
        String sql =
            "UPDATE casier c SET etat_casier = 'libre' "
          + " WHERE c.etat_casier = 'occupe' "
          + "   AND NOT EXISTS (SELECT * FROM depot d "
          + "                    WHERE d.id_casier = c.id_casier "
          + "                      AND NOT EXISTS (SELECT * FROM retrait r "
          + "                                       WHERE r.id_depot = d.id_depot "
          + "                                         AND r.statut_retrait = 'succes'))";
        try (Connection bdd = DriverManager.getConnection(urlBdd, utilisateurBdd, motDePasseBdd);
             PreparedStatement requete = bdd.prepareStatement(sql)) {
            int liberes = requete.executeUpdate();
            if (liberes > 0) {
                System.out.println("Remise en état : " + liberes + " casier(s) libéré(s).");
            }
        } catch (SQLException e) {
            System.err.println("Remise en état impossible : " + e.getMessage());
        }
    }

    /** Prend en charge une borne du début à la fin de sa connexion. */
    private static void gererClient(Socket client, int numero) {
        String prefixe = "[borne " + numero + "] ";
        System.out.println(prefixe + "connectée depuis " + client.getInetAddress().getHostAddress());

        try (Socket connexion = client;
             BufferedReader entree = new BufferedReader(
                 new InputStreamReader(connexion.getInputStream(), StandardCharsets.UTF_8));
             BufferedWriter sortie = new BufferedWriter(
                 new OutputStreamWriter(connexion.getOutputStream(), StandardCharsets.UTF_8))) {

            // Le serveur se présente toujours en premier, même si la base est en panne :
            // la borne reçoit ainsi BIENVENUE puis l'erreur, et non une erreur isolée.
            envoyer(sortie, "BIENVENUE ColiBox", prefixe);

            try (Connection bdd = DriverManager.getConnection(urlBdd, utilisateurBdd, motDePasseBdd)) {
                traiterClient(entree, sortie, bdd, prefixe);
            } catch (SQLException e) {
                // La borne est prévenue au lieu de voir la connexion se fermer sans explication.
                System.err.println(prefixe + "base de données indisponible : " + e.getMessage());
                envoyer(sortie, "ERREUR SERVICE_INDISPONIBLE", prefixe);
            }

        } catch (IOException e) {
            System.err.println(prefixe + "erreur de communication : " + e.getMessage());
        }

        System.out.println(prefixe + "déconnectée.");
    }

    /** Gère toute la session d'une borne. */
    private static void traiterClient(BufferedReader entree, BufferedWriter sortie,
                                      Connection bdd, String prefixe) throws IOException {
        Session session = new Session();   // BIENVENUE a déjà été envoyé par gererClient

        try {
            String ligne;
            while ((ligne = entree.readLine()) != null) {
                System.out.println(prefixe + "reçu : " + ligne);

                ligne = ligne.trim();
                if (ligne.isEmpty()) {
                    envoyer(sortie, "ERREUR COMMANDE_VIDE", prefixe);
                    continue;
                }

                String[] mots = ligne.split("\\s+");
                String commande = mots[0].toUpperCase(Locale.ROOT);

                if (commande.equals("QUITTER")) {
                    envoyer(sortie, "AU_REVOIR", prefixe);
                    return;
                }

                String reponse;
                try {
                    reponse = traiterCommande(commande, mots, session, bdd);
                } catch (SQLException e) {
                    System.err.println(prefixe + "erreur SQL : " + e.getMessage());
                    reponse = "ERREUR BASE_DE_DONNEES";
                }
                envoyer(sortie, reponse, prefixe);
            }
            System.out.println(prefixe + "connexion fermée sans QUITTER.");
        } finally {
            abandonnerOperation(session, bdd, prefixe);
        }
    }

    /** Traite une commande du protocole et renvoie la ligne à répondre. */
    private static String traiterCommande(String commande, String[] mots, Session session, Connection bdd)
            throws SQLException {
        switch (commande) {
            case "IDENTIFIER":
                if (mots.length < 2) return "ERREUR ARGUMENT_MANQUANT";
                if (session.operation != null) return "ERREUR OPERATION_EN_COURS";
                return identifier(mots[1], session, bdd);

            case "DEPOSER":
                if (session.idConsigne == 0) return "ERREUR NON_IDENTIFIE";
                if (mots.length < 3) return "ERREUR ARGUMENT_MANQUANT";
                if (session.operation != null) return "ERREUR OPERATION_EN_COURS";
                return deposer(mots[1], mots[2], session, bdd);

            case "RETIRER":
                if (session.idConsigne == 0) return "ERREUR NON_IDENTIFIE";
                if (mots.length < 2) return "ERREUR ARGUMENT_MANQUANT";
                if (session.operation != null) return "ERREUR OPERATION_EN_COURS";
                return retirer(mots[1], session, bdd);

            case "CONFIRMER_DEPOT":
                if (mots.length < 2) return "ERREUR ARGUMENT_MANQUANT";
                if (!operationAttendue(session, "DEPOT", mots[1])) return "ERREUR OPERATION_INVALIDE";
                return confirmerDepot(session, bdd);

            case "CONFIRMER_RETRAIT":
                if (mots.length < 2) return "ERREUR ARGUMENT_MANQUANT";
                if (!operationAttendue(session, "RETRAIT", mots[1])) return "ERREUR OPERATION_INVALIDE";
                return confirmerRetrait(session, bdd);

            default:
                return "ERREUR COMMANDE_INCONNUE";
        }
    }

    // -----------------------------------------------------------------
    // IDENTIFIER <code_consigne>
    // -----------------------------------------------------------------
    private static String identifier(String codeConsigne, Session session, Connection bdd) throws SQLException {
        String sql = "SELECT id_consigne, en_service FROM consigne WHERE code_consigne = ?";
        try (PreparedStatement requete = bdd.prepareStatement(sql)) {
            requete.setString(1, codeConsigne);
            try (ResultSet resultat = requete.executeQuery()) {
                if (!resultat.next()) return "ERREUR CONSIGNE_INCONNUE";
                if (!resultat.getBoolean("en_service")) return "ERREUR CONSIGNE_HORS_SERVICE";
                session.idConsigne = resultat.getInt("id_consigne");
            }
        }
        return "IDENTIFICATION_OK " + codeConsigne;
    }

    // -----------------------------------------------------------------
    // DEPOSER <numero_suivi> <matricule_livreur>
    // -----------------------------------------------------------------
    private static String deposer(String numeroSuivi, String matricule, Session session, Connection bdd)
            throws SQLException {
        // Q1 : le livreur est-il actif, et sa société a-t-elle accès à cette consigne à cette heure ?
        int idLivreur;
        String sqlLivreur =
            "SELECT l.id_livreur, l.statut_actif, a.horaire_limite "
          + "  FROM livreur l "
          + "  LEFT JOIN acceder a ON a.id_societe = l.id_societe AND a.id_consigne = ? "
          + " WHERE l.matricule_pro = ?";
        try (PreparedStatement requete = bdd.prepareStatement(sqlLivreur)) {
            requete.setInt(1, session.idConsigne);
            requete.setString(2, matricule);
            try (ResultSet resultat = requete.executeQuery()) {
                if (!resultat.next()) return "ERREUR LIVREUR_INCONNU";
                if (!resultat.getBoolean("statut_actif")) return "ERREUR LIVREUR_INACTIF";
                if (resultat.getTime("horaire_limite") == null) return "ERREUR ACCES_REFUSE";
                LocalTime limite = resultat.getTime("horaire_limite").toLocalTime();
                if (LocalTime.now().isAfter(limite)) return "ERREUR HORAIRE_DEPASSE";
                idLivreur = resultat.getInt("id_livreur");
            }
        }

        // Q2 : le colis existe-t-il, et n'a-t-il pas déjà été déposé ?
        int idColis;
        double poids;
        String sqlColis =
            "SELECT co.id_colis, co.poids_kg, "
          + "       EXISTS (SELECT * FROM depot d WHERE d.id_colis = co.id_colis) AS deja_depose "
          + "  FROM colis co "
          + " WHERE co.numero_suivi = ?";
        try (PreparedStatement requete = bdd.prepareStatement(sqlColis)) {
            requete.setString(1, numeroSuivi);
            try (ResultSet resultat = requete.executeQuery()) {
                if (!resultat.next()) return "ERREUR COLIS_INCONNU";
                if (resultat.getBoolean("deja_depose")) return "ERREUR COLIS_DEJA_DEPOSE";
                idColis = resultat.getInt("id_colis");
                poids = resultat.getDouble("poids_kg");
            }
        }

        // Q3 + O1 : réserver le plus petit casier libre assez grand pour le colis.
        // La condition etat_casier = 'libre' empêche d'attribuer deux fois le même casier,
        // même si deux bornes déposent exactement au même instant.
        String sqlCasier =
            "UPDATE casier SET etat_casier = 'occupe' "
          + " WHERE etat_casier = 'libre' "
          + "   AND id_casier = (SELECT id_casier FROM casier "
          + "                     WHERE id_consigne = ? "
          + "                       AND etat_casier = 'libre' "
          + "                       AND taille IN (" + taillesAcceptees(poids) + ") "
          + "                     ORDER BY CASE taille WHEN 'S' THEN 1 WHEN 'M' THEN 2 ELSE 3 END, "
          + "                              numero_porte "
          + "                     LIMIT 1) "
          + " RETURNING id_casier, numero_porte";
        try (PreparedStatement requete = bdd.prepareStatement(sqlCasier)) {
            requete.setInt(1, session.idConsigne);
            try (ResultSet resultat = requete.executeQuery()) {
                if (!resultat.next()) return "ERREUR AUCUN_CASIER_LIBRE";
                session.operation = new OperationEnAttente(
                    "DEPOT", resultat.getInt("id_casier"), idColis, idLivreur, 0);
                return "OUVRIR_CASIER " + resultat.getInt("numero_porte") + " " + session.operation.identifiant;
            }
        }
    }

    /** Tailles de casier possibles selon le poids : S jusqu'à 2 kg, M jusqu'à 10 kg, L au-delà. */
    private static String taillesAcceptees(double poids) {
        if (poids <= 2) return "'S', 'M', 'L'";
        if (poids <= 10) return "'M', 'L'";
        return "'L'";
    }

    // -----------------------------------------------------------------
    // CONFIRMER_DEPOT <identifiant>  (le livreur a fermé la porte)
    // -----------------------------------------------------------------
    private static String confirmerDepot(Session session, Connection bdd) throws SQLException {
        OperationEnAttente op = session.operation;
        LocalDateTime maintenant = LocalDateTime.now();

        // O2 : enregistrer le dépôt (le casier est déjà passé à « occupe » en O1)
        String sql =
            "INSERT INTO depot (id_colis, id_livreur, id_casier, date_depot, date_expiration) "
          + "VALUES (?, ?, ?, ?, ?)";
        try (PreparedStatement requete = bdd.prepareStatement(sql)) {
            requete.setInt(1, op.idColis);
            requete.setInt(2, op.idLivreur);
            requete.setInt(3, op.idCasier);
            requete.setTimestamp(4, Timestamp.valueOf(maintenant));
            requete.setTimestamp(5, Timestamp.valueOf(maintenant.plusDays(DUREE_GARDE_JOURS)));
            requete.executeUpdate();
        }

        session.operation = null;
        return "DEPOT_OK " + op.identifiant;
    }

    // -----------------------------------------------------------------
    // RETIRER <code_pin>
    // -----------------------------------------------------------------
    private static String retirer(String codePin, Session session, Connection bdd) throws SQLException {
        // Q4 : un colis non retiré correspond-il à ce code dans cette consigne ?
        String sql =
            "SELECT d.id_depot, ca.id_casier, ca.numero_porte, "
          + "       d.date_expiration < CURRENT_TIMESTAMP AS expire "
          + "  FROM colis co "
          + "  JOIN depot d   ON d.id_colis   = co.id_colis "
          + "  JOIN casier ca ON ca.id_casier = d.id_casier "
          + " WHERE co.code_pin_retrait = ? "
          + "   AND ca.id_consigne = ? "
          + "   AND NOT EXISTS (SELECT * FROM retrait r "
          + "                    WHERE r.id_depot = d.id_depot AND r.statut_retrait = 'succes')";
        int idDepot;
        int idCasier;
        int numeroPorte;
        try (PreparedStatement requete = bdd.prepareStatement(sql)) {
            requete.setString(1, codePin);
            requete.setInt(2, session.idConsigne);
            try (ResultSet resultat = requete.executeQuery()) {
                if (!resultat.next()) return "ERREUR CODE_INVALIDE";
                idDepot = resultat.getInt("id_depot");
                idCasier = resultat.getInt("id_casier");
                numeroPorte = resultat.getInt("numero_porte");
                if (resultat.getBoolean("expire")) {
                    // O6 : la tentative est enregistrée comme un échec
                    enregistrerRetrait(idDepot, "echec", bdd);
                    return "ERREUR CODE_EXPIRE";
                }
            }
        }

        session.operation = new OperationEnAttente("RETRAIT", idCasier, 0, 0, idDepot);
        return "OUVRIR_CASIER " + numeroPorte + " " + session.operation.identifiant;
    }

    // -----------------------------------------------------------------
    // CONFIRMER_RETRAIT <identifiant>  (le destinataire a fermé la porte)
    // -----------------------------------------------------------------
    private static String confirmerRetrait(Session session, Connection bdd) throws SQLException {
        OperationEnAttente op = session.operation;

        // O4 + O5 dans une transaction : les deux sont faits, ou aucun
        bdd.setAutoCommit(false);
        try {
            enregistrerRetrait(op.idDepot, "succes", bdd);
            try (PreparedStatement requete = bdd.prepareStatement(
                    "UPDATE casier SET etat_casier = 'libre' WHERE id_casier = ?")) {
                requete.setInt(1, op.idCasier);
                requete.executeUpdate();
            }
            bdd.commit();
        } catch (SQLException e) {
            bdd.rollback();
            throw e;
        } finally {
            bdd.setAutoCommit(true);
        }

        session.operation = null;
        return "RETRAIT_OK " + op.identifiant;
    }

    /** O4 / O6 : enregistre une tentative de retrait réussie ou échouée. */
    private static void enregistrerRetrait(int idDepot, String statut, Connection bdd) throws SQLException {
        String sql = "INSERT INTO retrait (id_depot, date_retrait, statut_retrait) VALUES (?, ?, ?)";
        try (PreparedStatement requete = bdd.prepareStatement(sql)) {
            requete.setInt(1, idDepot);
            requete.setTimestamp(2, Timestamp.valueOf(LocalDateTime.now()));
            requete.setString(3, statut);
            requete.executeUpdate();
        }
    }

    /** Vérifie que la confirmation reçue correspond à l'opération en attente. */
    private static boolean operationAttendue(Session session, String type, String identifiant) {
        return session.operation != null
            && session.operation.type.equals(type)
            && session.operation.identifiant.equals(identifiant);
    }

    /**
     * O3 : si la borne se déconnecte avant de confirmer un dépôt,
     * le casier réservé redevient libre.
     */
    private static void abandonnerOperation(Session session, Connection bdd, String prefixe) {
        if (session.operation == null || !session.operation.type.equals("DEPOT")) return;
        try (PreparedStatement requete = bdd.prepareStatement(
                "UPDATE casier SET etat_casier = 'libre' WHERE id_casier = ? AND etat_casier = 'occupe'")) {
            requete.setInt(1, session.operation.idCasier);
            requete.executeUpdate();
            System.out.println(prefixe + "dépôt non confirmé : casier "
                             + session.operation.idCasier + " libéré.");
        } catch (SQLException e) {
            System.err.println(prefixe + "impossible de libérer le casier : " + e.getMessage());
        }
        session.operation = null;
    }

    /** Envoie une ligne complète au client. */
    private static void envoyer(BufferedWriter sortie, String message, String prefixe) throws IOException {
        sortie.write(message);
        sortie.newLine();
        sortie.flush();
        System.out.println(prefixe + "envoyé : " + message);
    }
}
