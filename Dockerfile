FROM docker.io/library/python:3.14-slim@sha256:6d1ef73b35eb9aa9e2e268517bc82e2e8ec7a74dbac397b46c70b020331084d0

LABEL org.opencontainers.image.title="ansible" \
      org.opencontainers.image.description="Ansible with the OpenSSH client and rsync, for CI jobs" \
      org.opencontainers.image.source="https://github.com/GabLeRoux/docker-ansible" \
      org.opencontainers.image.licenses="MIT"

COPY requirements.txt ./

# The upgrade brings Debian security fixes that are newer than the pinned base image.
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends \
    openssh-client \
    rsync \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir --require-hashes --only-binary :all: -r requirements.txt

CMD ["ansible"]
