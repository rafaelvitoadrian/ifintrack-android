'use strict';
exports.readTransactions = async (...args) => {
  const { readTransactions } = await import('./transaction-stream.mjs');
  return readTransactions(...args);
};
