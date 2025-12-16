# Multi-stage build for React + Node.js application

# Stage 1: Build React frontend
FROM node:18-alpine AS frontend-build
WORKDIR /app

# Copy frontend package files
COPY package*.json ./
RUN npm ci --only=production

# Copy frontend source
COPY . .

# Build React app
RUN npm run build || echo "Build step skipped - no build script"

# Stage 2: Setup Node.js backend (if exists)
FROM node:18-alpine AS backend-setup
WORKDIR /app/server

# Copy backend package files if they exist
COPY server/package*.json ./server/ 2>/dev/null || true
COPY api/package*.json ./api/ 2>/dev/null || true

# Install backend dependencies
RUN if [ -f "./server/package.json" ]; then \
      cd server && npm ci --only=production; \
    elif [ -f "./api/package.json" ]; then \
      cd api && npm ci --only=production; \
    fi

# Stage 3: Production image
FROM node:18-alpine
WORKDIR /app

# Install serve for serving React build (if no backend)
RUN npm install -g serve

# Copy frontend build from stage 1
COPY --from=frontend-build /app/build ./build 2>/dev/null || \
     COPY --from=frontend-build /app/dist ./build 2>/dev/null || \
     COPY --from=frontend-build /app/public ./build

# Copy backend files if they exist
COPY --from=backend-setup /app/server ./server 2>/dev/null || true
COPY --from=backend-setup /app/api ./api 2>/dev/null || true

# Copy application code
COPY . .

# Expose ports
EXPOSE 3000 8080

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=40s --retries=3 \
  CMD node -e "require('http').get('http://localhost:3000/health', (r) => process.exit(r.statusCode === 200 ? 0 : 1))" || \
      wget --no-verbose --tries=1 --spider http://localhost:3000/health || exit 1

# Start application
# This script tries multiple start methods based on what's available
CMD if [ -f "server/index.js" ]; then \
      node server/index.js; \
    elif [ -f "api/index.js" ]; then \
      node api/index.js; \
    elif [ -f "server.js" ]; then \
      node server.js; \
    else \
      serve -s build -l 3000; \
    fi
