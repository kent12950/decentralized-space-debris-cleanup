import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Can register operator",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'register-operator', [
                types.uint(5),
                types.list([types.uint(400), types.uint(500), types.uint(800)]),
                types.uint(10000000)
            ], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.height, 2);
        block.receipts[0].result.expectOk().expectPrincipal(operator.address);
    },
});

Clarinet.test({
    name: "Can propose cleanup mission",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const cleanupCompany = accounts.get('wallet_2')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'propose-cleanup-mission', [
                types.list([types.uint(101), types.uint(102), types.uint(103)]),
                types.uint(5000000),
                types.uint(400),
                types.ascii("Targeted Removal"),
                types.uint(100),  // target completion in blocks
                types.uint(85)    // 85% success rate
            ], cleanupCompany.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk().expectUint(1);
    },
});

Clarinet.test({
    name: "Can assess operator cost for mission",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        const cleanupCompany = accounts.get('wallet_2')!;
        
        // First register operator and propose mission
        let setupBlock = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'register-operator', [
                types.uint(10),
                types.list([types.uint(400), types.uint(500)]),
                types.uint(5000000)
            ], operator.address),
            
            Tx.contractCall('cleanup-cost-distributor', 'propose-cleanup-mission', [
                types.list([types.uint(201), types.uint(202)]),
                types.uint(3000000),
                types.uint(500),
                types.ascii("LEO Cleanup"),
                types.uint(200),
                types.uint(90)
            ], cleanupCompany.address)
        ]);
        
        // Then assess cost
        let block = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'assess-operator-cost', [
                types.uint(1),  // mission-id
                operator.address,
                types.uint(3),  // satellites-at-risk
                types.uint(70)  // orbital-overlap percentage
            ], cleanupCompany.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk();
    },
});

Clarinet.test({
    name: "Can contribute to mission",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        const cleanupCompany = accounts.get('wallet_2')!;
        
        // Setup: register operator, propose mission, and assess cost
        let setupBlock = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'register-operator', [
                types.uint(8),
                types.list([types.uint(600), types.uint(700)]),
                types.uint(8000000)
            ], operator.address),
            
            Tx.contractCall('cleanup-cost-distributor', 'propose-cleanup-mission', [
                types.list([types.uint(301), types.uint(302), types.uint(303)]),
                types.uint(4500000),
                types.uint(600),
                types.ascii("MEO Cleanup"),
                types.uint(150),
                types.uint(80)
            ], cleanupCompany.address),
            
            Tx.contractCall('cleanup-cost-distributor', 'assess-operator-cost', [
                types.uint(1),
                operator.address,
                types.uint(2),
                types.uint(50)
            ], cleanupCompany.address)
        ]);
        
        // Now contribute to the mission
        let block = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'contribute-to-mission', [
                types.uint(1),      // mission-id
                types.uint(750000)  // contribution amount
            ], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk().expectBool(true);
    },
});

Clarinet.test({
    name: "Can get system stats",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        const cleanupCompany = accounts.get('wallet_2')!;
        
        // Add some activity first
        let setupBlock = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'register-operator', [
                types.uint(6),
                types.list([types.uint(450)]),
                types.uint(3000000)
            ], operator.address),
            
            Tx.contractCall('cleanup-cost-distributor', 'propose-cleanup-mission', [
                types.list([types.uint(401)]),
                types.uint(2000000),
                types.uint(450),
                types.ascii("Single Target"),
                types.uint(50),
                types.uint(95)
            ], cleanupCompany.address)
        ]);
        
        let block = chain.mineBlock([
            Tx.contractCall('cleanup-cost-distributor', 'get-system-stats', [], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        const stats = block.receipts[0].result.expectOk().expectTuple();
        assertEquals(stats['total-missions'], types.uint(1));
    },
});