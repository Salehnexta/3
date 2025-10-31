const swaggerJsdoc = require('swagger-jsdoc')
const swaggerUi = require('swagger-ui-express')

const options = {
  definition: {
    openapi: '3.0.0',
    info: {
      title: 'NAE-2 Frontend API',
      version: '1.0.0',
      description: 'API documentation for NAE-2 Frontend Service',
    },
    servers: [
      {
        url: 'http://localhost:3002',
        description: 'Development server',
      },
    ],
  },
  apis: ['./server.js'],
}

const specs = swaggerJsdoc(options)

module.exports = {
  swaggerUi,
  specs,
  serve: swaggerUi.serve,
  setup: swaggerUi.setup(specs, {
    explorer: true,
  }),
}
