# NAE-2 Architecture Audit Report
**تاريخ المراجعة**: 31 أكتوبر 2025  
**الحالة**: تحليل شامل للوضع الحالي مقابل أفضل الممارسات

---

## 📊 الملخص التنفيذي

### ✅ **النقاط القوية (Excellent)**
1. **Circuit Breaker موجود ومُطبق** في ai-engine
2. **Fallback patterns** موجودة في model routing
3. **Structured logging** مع structlog
4. **معمارية واضحة** مع فصل الاهتمامات

### ⚠️ **الفجوات الحرجة (Critical Gaps)**
1. **لا يوجد Orchestrator circuit breaker** في ai-engine
2. **لا policy versioning** أو in-memory cache
3. **لا cache invalidation verification** pattern
4. **لا specialization pack manifest/versioning**
5. **لا feedback validation** (outlier detection)

---

## 🔍 تحليل مفصل حسب الأولوية

### **Priority 1: Critical (يجب إصلاحها فوراً)**

#### 1.1 Orchestrator Circuit Breaker ❌
**الوضع الحالي:**
- ai-engine يستدعي orchestrator بدون circuit breaker
- timeout محدد (5s) لكن بدون fallback
- إذا تعطل orchestrator، كل الطلبات تفشل

**المطلوب:**
```python
# في ai-engine/app/core/circuit_breaker.py
orchestrator_breaker = CircuitBreaker(
    fail_max=3,
    reset_timeout=30,
    listeners=[LoggingListener()],
    name="orchestrator",
)

# في ai-engine/app/core/ai_service.py
@with_circuit_breaker(orchestrator_breaker, fallback=simple_rag_fallback)
async def call_orchestrator(self, request):
    # استدعاء orchestrator
    pass

async def simple_rag_fallback(self, request):
    """Fallback: استخدام RAG بسيط بدون orchestrator"""
    return await self.rag_learner.simple_search(request.query)
```

**المقاييس المطلوبة:**
- `orchestrator_timeout_count`
- `orchestrator_fallback_count`
- `orchestrator_circuit_breaker_state`

---

#### 1.2 Policy Versioning ❌
**الوضع الحالي:**
- لا يوجد نظام versioning للسياسات
- policy.updated يُنشر لكن بدون version tracking
- خطر: خدمات مختلفة تستخدم نسخ مختلفة

**المطلوب:**
```python
# في feedback-processor
class PolicyUpdate:
    version: str  # semver: "1.2.3"
    timestamp: datetime
    changes: Dict[str, Any]
    rollback_version: str
    canary_percentage: int = 5

# في ai-engine/orchestrator
class PolicyCache:
    def __init__(self):
        self.current_version = None
        self.policies = {}
        self.redis = Redis()
    
    async def check_for_updates(self):
        """Poll Redis كل 10 ثوان"""
        latest = await self.redis.get("policy:latest_version")
        if latest != self.current_version:
            await self.load_policy(latest)
```

**Schema في Redis:**
```
policy:latest_version = "1.2.3"
policy:1.2.3 = {json policy data}
policy:1.2.3:metadata = {
    "timestamp": "2025-10-31T14:00:00Z",
    "applied_to": ["ai-engine-1", "orchestrator-2"],
    "canary_percentage": 5
}
```

---

#### 1.3 Cache Invalidation Verification ❌
**الوضع الحالي:**
- RAG Learner → doc.ingested → RabbitMQ
- لا تحقق من نجاح invalidation
- خطر: كاش قديم يبقى

**المطلوب:**
```python
# في rag-learner
async def ingest_document(self, doc):
    # 1. حفظ في Postgres
    await db.save(doc)
    
    # 2. كتابة flag
    await db.execute(
        "UPDATE documents SET cache_invalidated_at = NOW() WHERE id = %s",
        (doc.id,)
    )
    
    # 3. نشر الحدث
    await rabbitmq.publish("doc.ingested", {
        "doc_id": doc.id,
        "timestamp": now()
    })
    
    # 4. تحقق بعد 5 ثوان
    await asyncio.sleep(5)
    invalidated = await redis.get(f"doc:{doc.id}:invalidated")
    if not invalidated:
        logger.error("cache_invalidation_failed", doc_id=doc.id)
        # إعادة المحاولة أو alert

# في consumer (ai-engine/orchestrator)
async def handle_doc_ingested(event):
    doc_id = event["doc_id"]
    
    # 1. حذف من الكاش
    await redis.delete(f"rag:doc:{doc_id}")
    
    # 2. تأكيد
    await redis.set(f"doc:{doc_id}:invalidated", "1", ex=300)
```

**Alert:**
```yaml
# في monitoring/alert_rules.yml
- alert: CacheInvalidationLag
  expr: cache_invalidation_lag_seconds > 60
  for: 2m
  labels:
    severity: critical
  annotations:
    summary: "Cache invalidation lag > 60s"
```

---

### **Priority 2: High (خلال أسبوع)**

#### 2.1 Specialization Pack Versioning ❌
**الوضع الحالي:**
- لا manifest.json
- لا versioning
- لا graceful rotation

**المطلوب:**
```json
// في specialization-pack/manifest.json
{
  "name": "vc-advisor",
  "version": "2.1.0",
  "checksum": "sha256:abc123...",
  "timestamp": "2025-10-31T14:00:00Z",
  "breaking_changes": [
    "deep_research_budget reduced from 10 to 8 hops"
  ],
  "compatible_with": {
    "ai-engine": ">=1.5.0",
    "orchestrator": ">=2.0.0",
    "rag-learner": ">=1.3.0"
  }
}
```

**Dockerfile:**
```dockerfile
FROM python:3.11-slim
COPY manifest.json /app/manifest.json
COPY policies/ /app/policies/
COPY prompts/ /app/prompts/

# Self-check عند البدء
RUN python -m app.validate_manifest
```

**Graceful Rotation:**
```python
# في ai-engine startup
async def load_specialization_pack():
    manifest = await read_manifest("/pack/manifest.json")
    
    # تحقق من التوافق
    if not is_compatible(manifest.version, AI_ENGINE_VERSION):
        logger.error("incompatible_pack_version")
        raise Exception("Pack version incompatible")
    
    # تحميل السياسات
    policies = await load_policies("/pack/policies/")
    
    # Health check
    await validate_policies(policies)
    
    logger.info("pack_loaded", version=manifest.version)
```

---

#### 2.2 Feedback Validation ❌
**الوضع الحالي:**
- لا validation للتقييمات
- خطر: adversarial input

**المطلوب:**
```python
# في feedback-processor
class FeedbackValidator:
    def __init__(self):
        self.user_reputation = {}  # user_id -> score
    
    async def validate(self, feedback):
        # 1. Outlier detection
        if self.is_outlier(feedback.rating):
            logger.warning("outlier_rating", user_id=feedback.user_id)
            return False
        
        # 2. Explanation required
        if len(feedback.explanation) < 10:
            return False
        
        # 3. User reputation
        reputation = self.user_reputation.get(feedback.user_id, 0.5)
        if reputation < 0.3:
            logger.warning("low_reputation_user", user_id=feedback.user_id)
            return False
        
        return True
    
    def is_outlier(self, rating):
        """تحقق من التوزيع الإحصائي"""
        recent_ratings = self.get_recent_ratings(limit=100)
        mean = np.mean(recent_ratings)
        std = np.std(recent_ratings)
        
        # Z-score > 3 = outlier
        z_score = abs((rating - mean) / std)
        return z_score > 3
```

---

### **Priority 3: Medium (خلال شهر)**

#### 3.1 Async Deep Research ⏳
**الوضع الحالي:**
- Orchestrator يعمل synchronously
- User ينتظر 30-60s

**المطلوب:**
```python
# في gateway
@app.post("/api/chat/deep")
async def deep_research(request):
    # 1. إنشاء session
    session_id = uuid4()
    await redis.set(f"session:{session_id}:status", "pending")
    
    # 2. بدء background task
    asyncio.create_task(
        orchestrator.deep_research(session_id, request.query)
    )
    
    # 3. إرجاع فوري
    return {
        "session_id": session_id,
        "status": "pending",
        "poll_url": f"/api/sessions/{session_id}"
    }

@app.get("/api/sessions/{session_id}")
async def get_session_status(session_id):
    status = await redis.get(f"session:{session_id}:status")
    result = await redis.get(f"session:{session_id}:result")
    
    return {
        "status": status,  # pending/in_progress/completed/failed
        "result": result if status == "completed" else None,
        "progress": await get_progress(session_id)
    }
```

---

#### 3.2 RAG Embedding Batching ⏳
**المطلوب:**
```python
# في rag-learner
class EmbeddingBatcher:
    def __init__(self):
        self.queue = asyncio.Queue()
        self.batch_size = 100
        self.batch_timeout = 5.0
    
    async def add_chunk(self, chunk):
        await self.queue.put(chunk)
    
    async def process_batches(self):
        while True:
            batch = []
            deadline = time.time() + self.batch_timeout
            
            # جمع batch
            while len(batch) < self.batch_size:
                timeout = max(0, deadline - time.time())
                try:
                    chunk = await asyncio.wait_for(
                        self.queue.get(), timeout=timeout
                    )
                    batch.append(chunk)
                except asyncio.TimeoutError:
                    break
            
            if batch:
                # Embed دفعة واحدة
                embeddings = await self.embed_batch(batch)
                await self.save_embeddings(embeddings)
```

---

## 📊 المقاييس المطلوبة (Grafana Dashboards)

### Dashboard 1: Resilience
```yaml
panels:
  - title: "Circuit Breaker States"
    metrics:
      - circuit_breaker_state{breaker="orchestrator"}
      - circuit_breaker_state{breaker="openai"}
      - circuit_breaker_state{breaker="database"}
  
  - title: "Fallback Usage"
    metrics:
      - orchestrator_fallback_count
      - model_router_fallback_count
  
  - title: "Timeout Rate"
    metrics:
      - rate(orchestrator_timeout_count[5m])
```

### Dashboard 2: Policy & Cache
```yaml
panels:
  - title: "Policy Version"
    metrics:
      - policy_current_version
      - policy_update_propagation_latency
  
  - title: "Cache Invalidation"
    metrics:
      - cache_invalidation_lag_seconds
      - cache_hit_rate
```

### Dashboard 3: Performance
```yaml
panels:
  - title: "End-to-End Latency"
    metrics:
      - histogram_quantile(0.95, chat_latency_seconds)
      - histogram_quantile(0.95, orchestrator_latency_seconds)
  
  - title: "Orchestrator Hops"
    metrics:
      - orchestrator_hops_count (histogram)
      - cost_per_hop
```

---

## ✅ Checklist التنفيذ

### الأسبوع 1
- [ ] إضافة orchestrator circuit breaker
- [ ] إضافة policy versioning في Redis
- [ ] إضافة cache invalidation verification
- [ ] إضافة specialization pack manifest.json
- [ ] إضافة feedback validation

### الأسبوع 2
- [ ] تطبيق async deep research
- [ ] تطبيق embedding batching
- [ ] إضافة Grafana dashboards
- [ ] إضافة alert rules

### الأسبوع 3-4
- [ ] Load testing (100 concurrent users)
- [ ] Chaos engineering tests
- [ ] Security audit
- [ ] Documentation update

---

## 🎯 النتيجة المتوقعة

بعد تطبيق هذه التحسينات:

| المقياس | قبل | بعد | التحسن |
|---------|-----|-----|--------|
| **Availability** | 95% | 99.5%+ | +4.5% |
| **P95 Latency** | 30s | 15s | -50% |
| **Fallback Success** | 0% | 95%+ | +95% |
| **Cache Staleness** | Unknown | <60s | Monitored |
| **Policy Propagation** | Unknown | <30s | Tracked |

---

## 📝 الخلاصة

**الوضع الحالي**: معمارية قوية مع circuit breakers أساسية ✓  
**الفجوات**: orchestrator resilience، policy versioning، cache verification  
**الأولوية**: Priority 1 items خلال أسبوع واحد  
**الهدف**: Production-ready system مع 99.5%+ availability
