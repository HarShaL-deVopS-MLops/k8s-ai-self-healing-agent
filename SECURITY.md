# Security

This project can patch Kubernetes Deployments automatically. Treat it accordingly.

- It is designed and tested for **lab / non-production** use, scoped to a single namespace.
- The LLM has no execution authority; fixes come only from the static allowlist in `agent.py`.
- Run it with the least-privilege RBAC in `k8s/rbac.yaml`.
- Never commit `.env`, kubeconfigs, API keys or SMTP credentials.

To report a vulnerability, please open a private security advisory on GitHub
(Security tab > Report a vulnerability) rather than a public issue.
