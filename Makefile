.PHONY: build-rag run-rag logs-rag clean-rag

build-rag:
docker-compose --env-file .env.test build nexta-rag-learner

run-rag:
docker-compose --env-file .env.test up -d nexta-rag-learner

logs-rag:
docker logs -f nexta-rag-learner

clean-rag:
docker-compose --env-file .env.test stop nexta-rag-learner
docker-compose --env-file .env.test rm -f nexta-rag-learner

build-orchestrator:
docker-compose --env-file .env.test build nexta-langgraph-orchestrator

run-orchestrator:
docker-compose --env-file .env.test up -d nexta-langgraph-orchestrator

logs-orchestrator:
docker logs -f nexta-langgraph-orchestrator

clean-orchestrator:
docker-compose --env-file .env.test stop nexta-langgraph-orchestrator
docker-compose --env-file .env.test rm -f nexta-langgraph-orchestrator

build-feedback:
	docker-compose --env-file .env.test build nexta-feedback-processor

run-feedback:
	docker-compose --env-file .env.test up -d nexta-feedback-processor

logs-feedback:
	docker logs -f nexta-feedback-processor

clean-feedback:
	docker-compose --env-file .env.test stop nexta-feedback-processor
	docker-compose --env-file .env.test rm -f nexta-feedback-processor

build-feedback:
docker-compose --env-file .env.test build nexta-feedback-processor
