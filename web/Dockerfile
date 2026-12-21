FROM node:22-alpine
ENV NODE_ENV=production PORT=3000 DB_FILE=/data/pineapple.db
WORKDIR /app
COPY package.json ./
COPY server ./server
COPY public ./public
# the database lives in /data; mount a volume there so it survives updates
RUN mkdir -p /data && chown -R node:node /data /app
USER node
EXPOSE 3000
VOLUME /data
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s CMD node -e "fetch('http://127.0.0.1:'+process.env.PORT+'/api/summary').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "--disable-warning=ExperimentalWarning", "server/index.js"]
