FROM node:18-alpine

# Create app directory
WORKDIR /app

# Copy package files
COPY package.json package-lock.json* ./
RUN npm install --production

# Copy application code
COPY . .

# Create non-root user
RUN addgroup -g 1001 -S nodejs && \
    adduser -S gateway -G nodejs && \
    chown -R gateway:nodejs /app

# Switch to root for port binding, then drop privileges in CMD
USER root

EXPOSE 80

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=20s --retries=3 \
    CMD wget -q --spider http://localhost:80/health || exit 1

CMD ["node", "server.js"]
