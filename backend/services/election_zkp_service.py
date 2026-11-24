
import hashlib
import json


class ElectionZKPService:

    def _challenge(self, values, q):

        encoded = json.dumps(
            [str(value) for value in values],
            separators=(",", ":"),
            ensure_ascii=True,
        ).encode("utf-8")

        digest = hashlib.sha256(encoded).digest()

        return int.from_bytes(digest, "big") % q

    def _valid_element(self, value, p, q):

        return (
            0 < value < p
            and pow(value, q, p) == 1
        )

    def verify_individual_proof(
        self,
        alpha,
        beta,
        proof,
        public_key,
        election_id,
        ballot_context,
    ):

        try:

            p = int(public_key["p"])
            q = int(public_key["q"])
            g = int(public_key["g"])
            y = int(public_key["y"])

            alpha = int(alpha)
            beta = int(beta)

            if not self._valid_element(alpha, p, q):
                return False

            if not self._valid_element(beta, p, q):
                return False

            if not isinstance(proof, list) or len(proof) != 2:
                return False

            challenges = []
            commitments = []

            for vote in (0, 1):

                branch = proof[vote]

                a = int(branch["a"])
                b = int(branch["b"])
                c = int(branch["challenge"])
                s = int(branch["response"])

                if not self._valid_element(a, p, q):
                    return False

                if not self._valid_element(b, p, q):
                    return False

                if not 0 <= c < q:
                    return False

                if not 0 <= s < q:
                    return False

                adjusted_beta = (
                    beta * pow(pow(g, vote, p), -1, p)
                ) % p

                left1 = pow(g, s, p)

                right1 = (
                    a * pow(alpha, c, p)
                ) % p

                if left1 != right1:
                    return False

                left2 = pow(y, s, p)

                right2 = (
                    b * pow(adjusted_beta, c, p)
                ) % p

                if left2 != right2:
                    return False

                challenges.append(c)
                commitments.extend([a, b])

            expected_challenge = self._challenge(
                [
                    "wahl-app-zkp-individual-v1",
                    election_id,
                    ballot_context,
                    p, q, g, y,
                    alpha, beta,
                    *commitments,
                ],
                q,
            )

            return (
                sum(challenges) % q
                == expected_challenge
            )

        except (
            ValueError,
            TypeError,
            KeyError,
            OverflowError,
        ):
            return False
       
    def verify_overall_proof(
        self,
        votes,
        proof,
        public_key,
        election_id,
        ballot_context,
        option_ids,
    ):
        try:
            p = int(public_key["p"])
            q = int(public_key["q"])
            g = int(public_key["g"])
            y = int(public_key["y"])

            if not isinstance(votes, list):
                return False

            if not 0 < len(option_ids) < q:
                return False

            if len(votes) != len(option_ids):
                return False

            if len(set(option_ids)) != len(option_ids):
                return False

            alpha_total = 1
            beta_total = 1

            for option_id, vote in zip(option_ids, votes):

                context = json.dumps(
                    [ballot_context, option_id],
                    separators=(",", ":"),
                    ensure_ascii=False,
                )

                if not self.verify_individual_proof(
                    alpha=vote["alpha"],
                    beta=vote["beta"],
                    proof=vote["proof"],
                    public_key=public_key,
                    election_id=election_id,
                    ballot_context=context,
                ):
                    return False

                alpha = int(vote["alpha"])
                beta = int(vote["beta"])

                alpha_total = (
                    alpha_total * alpha
                ) % p

                beta_total = (
                    beta_total * beta
                ) % p

            a = int(proof["a"])
            b = int(proof["b"])
            c = int(proof["challenge"])
            s = int(proof["response"])

            if not self._valid_element(a, p, q):
                return False

            if not self._valid_element(b, p, q):
                return False

            if not 0 <= c < q:
                return False

            if not 0 <= s < q:
                return False

            adjusted_beta = (
                beta_total * pow(g, -1, p)
            ) % p

            expected_challenge = self._challenge(
                [
                    "wahl-app-zkp-overall-v1",
                    election_id,
                    ballot_context,
                    p, q, g, y,
                    len(option_ids),
                    *option_ids,
                    alpha_total,
                    beta_total,
                    a, b,
                ],
                q,
            )

            if c != expected_challenge:
                return False

            left1 = pow(g, s, p)

            right1 = (
                a * pow(alpha_total, c, p)
            ) % p

            left2 = pow(y, s, p)

            right2 = (
                b * pow(adjusted_beta, c, p)
            ) % p

            return (
                left1 == right1
                and left2 == right2
            )

        except (
            ValueError,
            TypeError,
            KeyError,
            OverflowError,
            AttributeError,
        ):
            return False
 
