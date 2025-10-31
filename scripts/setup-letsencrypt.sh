#!/bin/bash
# Security Engineer - Pass 3: Let's Encrypt Production Setup

set -e

DOMAIN="${1:-your-domain.com}"
EMAIL="${2:-admin@your-domain.com}"
CERT_DIR="./configs/nginx/ssl"
CERTBOT_DIR="./configs/nginx/certbot"

if [ "$DOMAIN" = "your-domain.com" ]; then
    echo "❌ Error: Please provide your actual domain name"
    echo "Usage: $0 your-domain.com your-email@domain.com"
    exit 1
fi

echo "🔒 Setting up Let's Encrypt for $DOMAIN..."

# Install certbot if not present
if ! command -v certbot &> /dev/null; then
    echo "📦 Installing certbot..."
    if [[ "$OSTYPE" == "darwin"* ]]; then
        brew install certbot
    elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
        sudo apt-get update && sudo apt-get install -y certbot
    fi
fi

# Create certbot directory
mkdir -p "$CERTBOT_DIR"

# Get certificate
echo "📜 Obtaining SSL certificate from Let's Encrypt..."
sudo certbot certonly --webroot \
    -w "$CERTBOT_DIR" \
    -d "$DOMAIN" \
    -d "www.$DOMAIN" \
    --email "$EMAIL" \
    --agree-tos \
    --non-interactive

# Copy certificates
sudo cp "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" "$CERT_DIR/cert.pem"
sudo cp "/etc/letsencrypt/live/$DOMAIN/privkey.pem" "$CERT_DIR/key.pem"
sudo chmod 600 "$CERT_DIR/key.pem"
sudo chmod 644 "$CERT_DIR/cert.pem"

echo "✅ Let's Encrypt certificates installed"
echo "📅 Certificates will expire in 90 days"
echo "🔄 Set up auto-renewal with: sudo certbot renew --dry-run"

# Create renewal script
cat > "./scripts/renew-ssl.sh" << 'EOF'
#!/bin/bash
sudo certbot renew --quiet
sudo cp "/etc/letsencrypt/live/$DOMAIN/fullchain.pem" ./configs/nginx/ssl/cert.pem
sudo cp "/etc/letsencrypt/live/$DOMAIN/privkey.pem" ./configs/nginx/ssl/key.pem
docker-compose exec nginx-ssl nginx -s reload
EOF

chmod +x "./scripts/renew-ssl.sh"

echo "✅ Auto-renewal script created: ./scripts/renew-ssl.sh"
echo "Add to crontab: 0 3 * * * /path/to/nae-2/scripts/renew-ssl.sh"
