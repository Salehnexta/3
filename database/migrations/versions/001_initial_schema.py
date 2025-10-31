"""Initial schema migration.

Revision ID: 001
Revises: 
Create Date: 2024-10-30

"""
from alembic import op
import sqlalchemy as sa
from sqlalchemy.dialects import postgresql

# revision identifiers
revision = '001'
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    """Apply migration."""
    # Extensions are handled by init scripts
    # This migration is a placeholder for tracking schema version
    pass


def downgrade() -> None:
    """Revert migration."""
    pass
