# 0002: Only signed images run in project namespaces

- Status: accepted
- Date: 2026-12-22
- Deciders: platform-team

## Context

The registry alone does not prove where an image came from. Anyone who can push to it, or who can change an image tag in this repo, could run code that never went through a build, a scan or a review.

## Decision

- **Kyverno refuses platform images without a valid signature** when a pod starts in a project namespace, or when `kubectl debug` adds a container to a running one.
- **The accepted signer is the shared release pipeline in `ci-workflows`**, not each service's repo. One rule covers every service, and a repo cannot get around the pipeline by signing for itself.
- **The image must also have an SBOM signed by the same pipeline.** Every running image can then be searched for a vulnerable package. The check proves that the SBOM exists and who made it, not that the image is free of vulnerabilities.
- **Signing is keyless.** The signature carries the pipeline's GitHub identity, so there is no signing key to store or leak.
- **If the check cannot run, the pod is refused.** Letting it through would make the check easy to avoid.
- **Images from other registries are not checked.** MongoDB and PostgreSQL are not built by our pipeline.
- **The background scan is off.** It needs registry access for another Kyverno component, and it would only report what was already checked at the start.

## Consequences

- A new pod needs Kyverno, the registry and the public signature log to be reachable. Running pods are not affected.
- Kyverno runs one admission replica. While it is down, no new pod starts in a project namespace. Run more before that matters.
- Changing the name or major version of the release workflow means changing the policy first.
