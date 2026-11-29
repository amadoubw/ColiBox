import socket

HOST = "127.0.0.1"
PORT = 4000
CODE_CONSIGNE = "CONSIGNE_001"

# Traduction des codes d'erreur du protocole en messages affichés sur la borne.
# Le protocole reste technique sur le réseau ; l'écran, lui, parle à un humain.
MESSAGES = {
    "SERVICE_INDISPONIBLE": "Service momentanément indisponible. Réessayez plus tard.",
    "CONSIGNE_INCONNUE":    "Cette borne n'est pas reconnue par le service.",
    "CONSIGNE_HORS_SERVICE": "Cette consigne est hors service.",
    "LIVREUR_INCONNU":      "Matricule inconnu.",
    "LIVREUR_INACTIF":      "Ce livreur n'est plus en activité.",
    "ACCES_REFUSE":         "Votre société n'est pas autorisée sur cette consigne.",
    "HORAIRE_DEPASSE":      "L'heure limite de dépôt est dépassée pour cette consigne.",
    "COLIS_INCONNU":        "Ce numéro de colis n'existe pas.",
    "COLIS_DEJA_DEPOSE":    "Ce colis a déjà été déposé.",
    "AUCUN_CASIER_LIBRE":   "Aucun casier disponible pour ce colis.",
    "CODE_INVALIDE":        "Code de retrait incorrect.",
    "CODE_EXPIRE":          "Ce colis a dépassé sa date de garde. Contactez le transporteur.",
    "BASE_DE_DONNEES":      "Erreur technique. Réessayez plus tard.",
}


def expliquer(reponse):
    """Transforme 'ERREUR CODE_EXPIRE' en une phrase lisible sur la borne."""
    if reponse.startswith("ERREUR "):
        code = reponse[len("ERREUR "):].strip()
        return MESSAGES.get(code, f"Opération refusée ({code}).")
    return reponse


class Borne:
    def __init__(self, host, port):
        self.sock = socket.create_connection((host, port), timeout=10)
        self.f = None
        try:
            self.f = self.sock.makefile("rw", encoding="utf-8", newline="\n")
            bienvenue = self.recevoir()
            print("<<", bienvenue)
            # le serveur doit se présenter en premier : sinon on ne parle pas
            # à un serveur ColiBox, ou il n'est pas en état de servir
            if not bienvenue.startswith("BIENVENUE"):
                raise ConnectionError(expliquer(bienvenue))
        except Exception:
            self.fermer()
            raise

    def envoyer(self, message):
        print(">>", message)
        self.f.write(message + "\n")
        self.f.flush()

    def recevoir(self):
        ligne = self.f.readline()
        if ligne == "":
            raise ConnectionError("Le serveur a fermé la connexion")
        return ligne.rstrip("\r\n")

    def echanger(self, message):
        self.envoyer(message)
        reponse = self.recevoir()
        print("<<", reponse)
        return reponse

    def identifier(self):
        reponse = self.echanger(f"IDENTIFIER {CODE_CONSIGNE}")
        if reponse.startswith("IDENTIFICATION_OK "):
            return True
        print(expliquer(reponse))
        return False

    def _operation(self, demande, confirmation, succes_attendu, texte):
        reponse = self.echanger(demande)
        mots = reponse.split()

        if len(mots) != 3 or mots[0] != "OUVRIR_CASIER":
            print(expliquer(reponse))
            return

        numero_casier, identifiant_operation = mots[1], mots[2]
        input(f"[SIMULATION] Casier {numero_casier} ouvert. "
              f"Appuie sur Entrée lorsque le colis est {texte}...")

        reponse = self.echanger(f"{confirmation} {identifiant_operation}")
        if reponse == f"{succes_attendu} {identifiant_operation}":
            print("Opération confirmée.")
        else:
            print("La confirmation n'a pas été acceptée :", expliquer(reponse))

    def deposer(self, numero_colis, matricule):
        self._operation(
            f"DEPOSER {numero_colis} {matricule}",
            "CONFIRMER_DEPOT",
            "DEPOT_OK",
            "déposé et la porte fermée",
        )

    def retirer(self, code_retrait):
        self._operation(
            f"RETIRER {code_retrait}",
            "CONFIRMER_RETRAIT",
            "RETRAIT_OK",
            "récupéré et la porte fermée",
        )

    def fermer(self):
        if self.f is not None:
            try:
                self.f.close()
            except OSError:
                pass
            self.f = None
        if self.sock is not None:
            try:
                self.sock.close()
            except OSError:
                pass
            self.sock = None

    def quitter(self):
        if self.f is None or self.sock is None:
            self.fermer()
            return
        try:
            self.echanger("QUITTER")
        except (OSError, ConnectionError, socket.timeout):
            pass
        finally:
            self.fermer()


def main():
    borne = None
    try:
        borne = Borne(HOST, PORT)
        if not borne.identifier():
            print("Identification refusée.")
            return

        while True:
            choix = input("1) Déposer  2) Retirer  3) Quitter > ").strip()
            if choix == "1":
                matricule = input("Matricule du livreur : ").strip()
                numero_colis = input("Numéro du colis : ").strip()
                if matricule and numero_colis:
                    borne.deposer(numero_colis, matricule)
                else:
                    print("Le matricule et le numéro du colis sont obligatoires.")
            elif choix == "2":
                code = input("Code de retrait : ").strip()
                if code:
                    borne.retirer(code)
                else:
                    print("Le code de retrait est obligatoire.")
            elif choix == "3":
                break
            else:
                print("Choix invalide. Saisis 1, 2 ou 3.")

    except (OSError, ConnectionError, socket.timeout) as erreur:
        print("Problème de communication avec le serveur :", erreur)
    except KeyboardInterrupt:
        print("\nArrêt demandé par l'utilisateur.")
    finally:
        if borne is not None:
            borne.quitter()


if __name__ == "__main__":
    main()
