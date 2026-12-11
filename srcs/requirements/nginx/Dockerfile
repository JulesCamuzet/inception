FROM debian:bookworm

ARG DOMAIN_NAME

RUN apt-get update && apt-get install -y --no-install-recommends nginx openssl \
    && rm -rf /var/lib/apt/lists/*

RUN mkdir -p /etc/nginx/ssl && openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/inception.key -out /etc/nginx/ssl/inception.crt \
    -subj "/C=FR/L=Paris/O=42/CN=${DOMAIN_NAME}"

COPY conf/inception.conf /etc/nginx/conf.d/inception.conf
RUN sed -i "s/__DOMAIN__/${DOMAIN_NAME}/" /etc/nginx/conf.d/inception.conf \
    && rm -f /etc/nginx/sites-enabled/default

EXPOSE 443
CMD ["nginx", "-g", "daemon off;"]
