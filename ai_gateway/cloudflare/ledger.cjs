'use strict';
class ActionLedger {
  constructor(sql) {
    this.sql = sql;
    sql.exec('CREATE TABLE IF NOT EXISTS actions (id TEXT PRIMARY KEY, signature TEXT NOT NULL, response TEXT, created_at INTEGER NOT NULL)');
  }
  claim(id, signature, now = Date.now()) {
    this.sql.exec('DELETE FROM actions WHERE created_at < ?', now - 86400000);
    const [existing] = this.sql.exec('SELECT signature, response FROM actions WHERE id = ?', id).toArray();
    if (existing) {
      if (existing.signature !== signature) return {state:'conflict'};
      return existing.response === null ? {state:'pending'} : {state:'done',response:JSON.parse(existing.response)};
    }
    const [count] = this.sql.exec('SELECT COUNT(*) AS total FROM actions').toArray();
    if (count.total >= 500) return {state:'full'};
    this.sql.exec('INSERT INTO actions (id, signature, created_at) VALUES (?, ?, ?)', id, signature, now);
    return {state:'new'};
  }
  complete(id, response) {
    this.sql.exec('UPDATE actions SET response = ? WHERE id = ?', JSON.stringify(response), id);
  }
}
module.exports = {ActionLedger};
