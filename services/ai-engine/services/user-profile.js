const { Pool } = require('pg');
const Redis = require('ioredis');

const pool = new Pool({
  host: process.env.POSTGRES_HOST || 'nae2-postgres',
  database: process.env.POSTGRES_DB || 'nexta_main',
  user: process.env.POSTGRES_USER || 'nexta',
  password: process.env.POSTGRES_PASSWORD,
  port: 5432
});

const redis = new Redis({
  host: process.env.REDIS_HOST || 'nae2-redis',
  password: process.env.REDIS_PASSWORD,
  port: 6379
});

class UserProfileService {
  async getProfile(userId) {
    try {
      // Try cache first
      const cached = await redis.get(`user_profile:${userId}`);
      if (cached) {
        return JSON.parse(cached);
      }
      
      // Query database
      const result = await pool.query(
        'SELECT * FROM user_profiles WHERE user_id = $1',
        [userId]
      );
      
      const profile = result.rows[0] || null;
      
      // Cache for 24 hours
      if (profile) {
        await redis.setex(
          `user_profile:${userId}`,
          86400,
          JSON.stringify(profile)
        );
      }
      
      return profile;
    } catch (error) {
      console.error('Error getting user profile:', error.message);
      return null;
    }
  }

  async createProfile(userId, data) {
    try {
      const result = await pool.query(`
        INSERT INTO user_profiles (
          user_id, first_name, preferred_title,
          specialization_sector, specialization_stage,
          specialization_region, communication_style
        ) VALUES ($1, $2, $3, $4, $5, $6, $7)
        ON CONFLICT (user_id) DO UPDATE SET
          first_name = EXCLUDED.first_name,
          preferred_title = EXCLUDED.preferred_title,
          specialization_sector = EXCLUDED.specialization_sector,
          specialization_stage = EXCLUDED.specialization_stage,
          specialization_region = EXCLUDED.specialization_region,
          communication_style = EXCLUDED.communication_style,
          updated_at = CURRENT_TIMESTAMP
        RETURNING *
      `, [
        userId,
        data.first_name,
        data.preferred_title || null,
        data.specialization_sector,
        data.specialization_stage,
        data.specialization_region,
        data.communication_style || 'balanced'
      ]);
      
      // Invalidate cache
      await redis.del(`user_profile:${userId}`);
      
      return result.rows[0];
    } catch (error) {
      console.error('Error creating user profile:', error.message);
      throw error;
    }
  }

  async updateProfile(userId, updates) {
    try {
      const fields = Object.keys(updates);
      const values = Object.values(updates);
      
      if (fields.length === 0) return;
      
      const setClause = fields
        .map((field, i) => `${field} = $${i + 2}`)
        .join(', ');
      
      await pool.query(
        `UPDATE user_profiles SET ${setClause}, updated_at = CURRENT_TIMESTAMP WHERE user_id = $1`,
        [userId, ...values]
      );
      
      // Invalidate cache
      await redis.del(`user_profile:${userId}`);
    } catch (error) {
      console.error('Error updating user profile:', error.message);
      throw error;
    }
  }
}

module.exports = new UserProfileService();
