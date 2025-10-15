import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Can register satellite",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const operator = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'register-satellite', [
                types.ascii("Test Satellite"),
                types.tuple({
                    altitude: types.uint(400),
                    inclination: types.uint(51),
                    eccentricity: types.uint(0)
                }),
                types.ascii("Communication"),
                types.uint(500),
                types.uint(1000000)
            ], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.height, 2);
        block.receipts[0].result.expectOk().expectUint(1);
    },
});

Clarinet.test({
    name: "Can track debris",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'track-debris', [
                types.tuple({
                    altitude: types.uint(800),
                    inclination: types.uint(98),
                    eccentricity: types.uint(5)
                }),
                types.uint(15),
                types.uint(25),
                types.ascii("Rocket Stage")
            ], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk().expectUint(1);
    },
});

Clarinet.test({
    name: "Can assess collision risk",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        
        // First register satellite and track debris
        let setupBlock = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'register-satellite', [
                types.ascii("Risk Assessment Sat"),
                types.tuple({
                    altitude: types.uint(400),
                    inclination: types.uint(51),
                    eccentricity: types.uint(0)
                }),
                types.ascii("Earth Observation"),
                types.uint(600),
                types.uint(2000000)
            ], operator.address),
            
            Tx.contractCall('debris-tracking-system', 'track-debris', [
                types.tuple({
                    altitude: types.uint(395),
                    inclination: types.uint(52),
                    eccentricity: types.uint(2)
                }),
                types.uint(10),
                types.uint(20),
                types.ascii("Debris Fragment")
            ], operator.address)
        ]);
        
        // Then assess collision risk
        let block = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'assess-collision-risk', [
                types.uint(1), // debris-id
                types.uint(1)  // satellite-id
            ], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        block.receipts[0].result.expectOk();
    },
});

Clarinet.test({
    name: "Can get system stats",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const operator = accounts.get('wallet_1')!;
        
        // Add some data first
        let setupBlock = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'register-satellite', [
                types.ascii("Stats Test Sat"),
                types.tuple({
                    altitude: types.uint(500),
                    inclination: types.uint(45),
                    eccentricity: types.uint(1)
                }),
                types.ascii("Navigation"),
                types.uint(300),
                types.uint(500000)
            ], operator.address),
            
            Tx.contractCall('debris-tracking-system', 'track-debris', [
                types.tuple({
                    altitude: types.uint(505),
                    inclination: types.uint(46),
                    eccentricity: types.uint(3)
                }),
                types.uint(8),
                types.uint(12),
                types.ascii("Paint Fleck")
            ], operator.address)
        ]);
        
        let block = chain.mineBlock([
            Tx.contractCall('debris-tracking-system', 'get-system-stats', [], operator.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        const stats = block.receipts[0].result.expectOk().expectTuple();
        assertEquals(stats['total-debris'], types.uint(1));
        assertEquals(stats['total-satellites'], types.uint(1));
    },
});