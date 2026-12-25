# Docker ansible

Docker image to use [`ansible`](https://www.ansible.com/) and `ssh` in a CI :+1:

It contains Python on Debian slim, the `ansible` community package, the OpenSSH client and `rsync`, for `linux/amd64` and `linux/arm64`. Nothing else: add what you need (`git`, `sshpass`, `unzip`...) with `apt-get update && apt-get install -y <package>`.

[![Docker Stars](https://img.shields.io/docker/stars/gableroux/ansible.svg)](https://hub.docker.com/r/gableroux/ansible)
[![Docker Pulls](https://img.shields.io/docker/pulls/gableroux/ansible.svg)](https://hub.docker.com/r/gableroux/ansible)

## Quick start

Run a playbook from the current directory:

```bash
docker run --rm -it -v "$PWD:/work" -w /work gableroux/ansible:15 ansible-playbook -i hosts deploy.yml
```

The same images are on Docker Hub (`gableroux/ansible`) and on GHCR (`ghcr.io/gableroux/ansible`).

<details>
<summary>GitLab CI example</summary>

```yaml
.ansible: &ansible
  stage: deploy
  when: manual
  image: gableroux/ansible:15
  before_script:
    # https://docs.gitlab.com/ee/ci/ssh_keys/
    - eval $(ssh-agent -s)
    - mkdir ~/.ssh/
    - chmod 700 ~/.ssh
    - echo "$SSH_CONFIG" > ~/.ssh/config
    - echo "$SSH_KNOWN_HOSTS" > ~/.ssh/known_hosts
    - chmod 644 ~/.ssh/known_hosts
    - echo "$SSH_PRIVATE_KEY" | tr -d '\r' | ssh-add - > /dev/null

deploy-example:
  <<: *ansible
  script:
    - ansible --version
    - ansible-playbook -i host-example deploy.yml
  only:
    - main
```

</details>

<details>
<summary>GitHub Actions example</summary>

```yaml
jobs:
  deploy:
    runs-on: ubuntu-latest
    container: gableroux/ansible:15
    steps:
      - uses: actions/checkout@v7
      - name: Run the playbook
        env:
          SSH_PRIVATE_KEY: ${{ secrets.SSH_PRIVATE_KEY }}
          SSH_KNOWN_HOSTS: ${{ secrets.SSH_KNOWN_HOSTS }}
        run: |
          eval "$(ssh-agent -s)"
          echo "$SSH_PRIVATE_KEY" | tr -d '\r' | ssh-add -
          echo "$SSH_KNOWN_HOSTS" > /etc/ssh/ssh_known_hosts
          ansible-playbook -i hosts deploy.yml
```

</details>

## Tags

| Tag | Example | Promise |
| --- | --- | --- |
| Ansible version | `15.1.0` | Published once, never replaced |
| Ansible version and date | `15.1.0-20270104` | Same Ansible, rebuilt with newer system packages. Never replaced |
| Major version | `15` | Moves to the newest image of that major version |
| `latest` | | Not maintained: on Docker Hub it is still an Alpine image from 2021 |

Tags such as `sha256-...` hold signatures. `4.10.0` and older tags are kept as they are: based on Alpine, without updates or signatures. When you upgrade from them, replace `apk add` with `apt-get install`.

### Pin an image

Use a full version, or add the digest to be sure of the exact content:

```bash
docker buildx imagetools inspect gableroux/ansible:15 # prints the digest
docker run --rm gableroux/ansible:15@sha256:<digest> ansible --version
```

### Verify an image

Images are signed by the workflow of this repository, without a long-lived key. With [cosign](https://docs.sigstore.dev/cosign/):

```bash
cosign verify gableroux/ansible:15 \
  --certificate-identity https://github.com/GabLeRoux/docker-ansible/.github/workflows/docker.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

Each image also carries its list of packages (SBOM) and its build provenance:

```bash
docker buildx imagetools inspect gableroux/ansible:15 --format '{{ json .SBOM }}'
docker buildx imagetools inspect gableroux/ansible:15 --format '{{ json .Provenance }}'
```

### Run as another user

The default user is root, so that jobs can install packages and write to `/root/.ssh`. Ansible also works as a user without privileges, with writable directories:

```bash
docker run --rm --user nobody -e HOME=/tmp -e ANSIBLE_REMOTE_TMP=/tmp/.ansible \
  -v "$PWD:/work" -w /work gableroux/ansible:15 ansible-playbook -i hosts deploy.yml
```

## Supported versions

Only the newest Ansible release gets rebuilds. See the [Ansible support table](https://docs.ansible.com/ansible/latest/reference_appendices/release_and_maintenance.html) for the Python versions that your hosts need.

## How a release happens

1. Dependabot proposes new versions of Ansible, of the base image and of the GitHub actions, at least 7 days after their release. A maintainer merges them.
2. Every merge, and every Monday, the [workflow](https://github.com/GabLeRoux/docker-ansible/blob/main/.github/workflows/docker.yml) builds both architectures, runs the [tests](https://github.com/GabLeRoux/docker-ansible/tree/main/tests), and stops if a high or critical vulnerability has a fix.
3. The tested images are signed and published. A rebuild with the same packages is not published.

To change the Ansible version by hand, edit `requirements.in`, then run:

```bash
uvx --python 3.14 --from pip-tools pip-compile --generate-hashes --strip-extras --allow-unsafe requirements.in
```

GitHub pauses the Monday run after 60 days without activity in the repository. Enable it again in the Actions tab.

## License

[MIT](LICENSE.md) © [Gabriel Le Breton](https://gableroux.com)
