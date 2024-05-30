FROM docker.io/library/python:3.12

COPY requirements.txt ./

RUN apt-get update && apt-get install -y --no-install-recommends \
    openssh-client \
    rsync \
    build-essential \
    libffi-dev \
    libssl-dev \
    cargo \
    && rm -rf /var/lib/apt/lists/*

RUN pip install --no-cache-dir --upgrade pip \
    && pip install --no-cache-dir -r requirements.txt

CMD ["ansible"]
