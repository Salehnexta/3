const { getCacheKey, getCachedResponse, setCachedResponse } = require('../server');

describe('Cache Utilities', () => {
  test('getCacheKey generates consistent hashes', () => {
    const input1 = { message: 'test' };
    const input2 = { message: 'test' };
    const input3 = { message: 'different' };

    const key1 = getCacheKey('chat', input1);
    const key2 = getCacheKey('chat', input2);
    const key3 = getCacheKey('chat', input3);

    expect(key1).toBe(key2);
    expect(key1).not.toBe(key3);
  });

  test('getCacheKey includes endpoint and variant', async () => {
    const input = { message: 'test' };
    const key1 = await getCacheKey('chat', input, 'control');
    const key2 = await getCacheKey('chat', input, 'variant_a');

    expect(key1).not.toBe(key2);
  });

  test('cache operations handle Redis unavailable', async () => {
    // Mock Redis as unavailable
    const originalRedis = global.redis;
    global.redis = null;

    const cacheKey = 'test_key';
    const response = { test: 'data' };

    // Should not throw errors when Redis is unavailable
    await expect(setCachedResponse(cacheKey, response)).resolves.not.toThrow();
    await expect(getCachedResponse(cacheKey)).resolves.toBeNull();

    global.redis = originalRedis;
  });
});
