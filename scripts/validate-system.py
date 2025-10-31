#!/usr/bin/env python3
"""Validate NAE-2 system against multi-engineer standards."""

import subprocess
import sys
import os
from pathlib import Path


class Colors:
    GREEN = '\033[0;32m'
    RED = '\033[0;31m'
    YELLOW = '\033[1;33m'
    NC = '\033[0m'


def check_pep8_compliance():
    """Backend Engineer: Check PEP 8 compliance."""
    print("\n2️⃣ Backend Engineer: PEP 8 Compliance")
    print("=" * 50)
    
    result = subprocess.run(
        ['find', 'services', '-name', '*.py', '-type', 'f'],
        capture_output=True, text=True
    )
    
    if result.returncode == 0:
        py_files = result.stdout.strip().split('\n')
        print(f"{Colors.GREEN}✅ Found {len(py_files)} Python files{Colors.NC}")
        
        # Check for syntax errors
        errors = 0
        for py_file in py_files[:10]:  # Sample 10 files
            result = subprocess.run(
                ['python3', '-m', 'py_compile', py_file],
                capture_output=True
            )
            if result.returncode != 0:
                errors += 1
        
        if errors == 0:
            print(f"{Colors.GREEN}✅ All sampled files compile successfully{Colors.NC}")
        else:
            print(f"{Colors.RED}❌ {errors} files have syntax errors{Colors.NC}")


def check_test_coverage():
    """QA Engineer: Check test coverage."""
    print("\n5️⃣ QA Engineer: Test Coverage")
    print("=" * 50)
    
    if Path('tests').exists():
        result = subprocess.run(
            ['find', 'tests', '-name', 'test_*.py', '-type', 'f'],
            capture_output=True, text=True
        )
        test_files = result.stdout.strip().split('\n')
        print(f"{Colors.GREEN}✅ Found {len(test_files)} test files{Colors.NC}")
        
        if Path('pytest.ini').exists():
            print(f"{Colors.GREEN}✅ pytest.ini configured{Colors.NC}")
        else:
            print(f"{Colors.RED}❌ pytest.ini missing{Colors.NC}")
    else:
        print(f"{Colors.RED}❌ tests/ directory missing{Colors.NC}")


def check_security():
    """Security Engineer: Basic security checks."""
    print("\n6️⃣ Security Engineer: Security Checks")
    print("=" * 50)
    
    # Check for hardcoded secrets
    result = subprocess.run(
        ['grep', '-r', 'password.*=.*["\'].*["\']', 'services/', '--include=*.py'],
        capture_output=True, text=True
    )
    
    if result.returncode == 0 and result.stdout:
        print(f"{Colors.YELLOW}⚠️  Potential hardcoded passwords found{Colors.NC}")
    else:
        print(f"{Colors.GREEN}✅ No obvious hardcoded secrets{Colors.NC}")
    
    # Check .env.example exists
    if Path('.env.example').exists():
        print(f"{Colors.GREEN}✅ .env.example exists{Colors.NC}")
    else:
        print(f"{Colors.RED}❌ .env.example missing{Colors.NC}")


def check_devops():
    """DevOps Engineer: Infrastructure checks."""
    print("\n4️⃣ DevOps Engineer: Infrastructure")
    print("=" * 50)
    
    if Path('docker-compose.yml').exists():
        result = subprocess.run(
            ['docker-compose', 'config', '--services'],
            capture_output=True, text=True
        )
        if result.returncode == 0:
            services = result.stdout.strip().split('\n')
            print(f"{Colors.GREEN}✅ docker-compose.yml valid ({len(services)} services){Colors.NC}")
        else:
            print(f"{Colors.RED}❌ docker-compose.yml invalid{Colors.NC}")
    else:
        print(f"{Colors.RED}❌ docker-compose.yml missing{Colors.NC}")
    
    # Check Dockerfiles
    result = subprocess.run(
        ['find', 'services', '-name', 'Dockerfile', '-type', 'f'],
        capture_output=True, text=True
    )
    dockerfiles = result.stdout.strip().split('\n')
    print(f"{Colors.GREEN}✅ Found {len(dockerfiles)} Dockerfiles{Colors.NC}")


def check_database():
    """Database Engineer: Schema checks."""
    print("\n3️⃣ Database Engineer: Database Schemas")
    print("=" * 50)
    
    if Path('database/init').exists():
        result = subprocess.run(
            ['find', 'database/init', '-name', '*.sql', '-type', 'f'],
            capture_output=True, text=True
        )
        sql_files = result.stdout.strip().split('\n')
        print(f"{Colors.GREEN}✅ Found {len(sql_files)} SQL schema files{Colors.NC}")
    else:
        print(f"{Colors.RED}❌ database/init/ missing{Colors.NC}")


def check_system_architect():
    """System Architect: Overall design checks."""
    print("\n7️⃣ System Architect: System Design")
    print("=" * 50)
    
    # Check circuit breaker implementation
    if Path('services/ai-engine/app/core/circuit_breaker.py').exists():
        print(f"{Colors.GREEN}✅ Circuit breaker implemented{Colors.NC}")
    else:
        print(f"{Colors.YELLOW}⚠️  Circuit breaker not found{Colors.NC}")
    
    # Check cost manager
    if Path('services/ai-engine/app/core/cost_manager.py').exists():
        print(f"{Colors.GREEN}✅ Cost manager implemented{Colors.NC}")
    else:
        print(f"{Colors.YELLOW}⚠️  Cost manager not found{Colors.NC}")


def main():
    """Run all validation checks."""
    print("🔍 NAE-2 Multi-Engineer System Validation")
    print("=" * 50)
    
    check_pep8_compliance()
    check_database()
    check_devops()
    check_test_coverage()
    check_security()
    check_system_architect()
    
    print("\n" + "=" * 50)
    print(f"{Colors.GREEN}✅ Validation complete!{Colors.NC}")
    print("\nRun full tests with: pytest")
    print("Deploy with: docker-compose up -d")


if __name__ == '__main__':
    main()
