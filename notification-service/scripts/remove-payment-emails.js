// Removes the email that older app versions saved with each payment.
//
//   node scripts/remove-payment-emails.js           shows how many, changes nothing
//   node scripts/remove-payment-emails.js --apply   removes them
//
// Uses the credentials in GOOGLE_APPLICATION_CREDENTIALS.

function withoutEmails(payments) {
    return payments.map((payment) => {
        const { userEmail, ...metadata } = payment.metadata || {};
        return { ...payment, metadata };
    });
}

const hasEmail = (order) => (order.payments || []).some((p) => p.metadata && 'userEmail' in p.metadata);

async function removeEmails(db, apply) {
    const orders = (await db.collection('requests').get()).docs.filter((d) => hasEmail(d.data()));
    if (apply) {
        for (const { ref } of orders) {
            await db.runTransaction(async (tx) => {
                const order = (await tx.get(ref)).data();
                tx.update(ref, { payments: withoutEmails(order.payments || []) });
            });
        }
    }
    return orders.length;
}

module.exports = { removeEmails };

if (require.main === module) {
    const { initializeApp, applicationDefault } = require('firebase-admin/app');
    const { getFirestore } = require('firebase-admin/firestore');
    initializeApp({ credential: applicationDefault() });
    const apply = process.argv.includes('--apply');
    removeEmails(getFirestore(), apply)
        .then((count) => console.log(`${apply ? 'Cleaned' : 'Would clean'} ${count} orders.`))
        .catch((error) => { console.error(error); process.exitCode = 1; });
}
