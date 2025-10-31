#!/bin/bash
# Security Engineer - Pass 3: SSL Certificate Generation
# Generate self-signed certificates for development

set -e

CERT_DIR="./configs/nginx/ssl"
mkdir -p "$CERT_DIR"

echo "🔒 Generating self-signed SSL certificate for development..."

openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout "$CERT_DIR/key.pem" \
    -out "$CERT_DIR/cert.pem" \
    -subj "/C=US/ST=State/L=City/O=NAE-2/OU=Development/CN=localhost" \
    -addext "subjectAltName=DNS:localhost,DNS:*.localhost,IP:127.0.0.1"

chmod 600 "$CERT_DIR/key.pem"
chmod 644 "$CERT_DIR/cert.pem"

echo "✅ Self-signed certificates generated in $CERT_DIR"
echo "⚠️  For production, use Let's Encrypt: ./scripts/setup-letsencrypt.sh"
