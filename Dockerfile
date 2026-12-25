FROM docker.io/library/python:3.14-slim

COPY requirements.txt ./

RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-client \
    rsync \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir -r requirements.txt

CMD ["ansible"]
