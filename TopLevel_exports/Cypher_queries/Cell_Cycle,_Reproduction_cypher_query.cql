:param ids => [ 'O60934','P15927','P20700','P54132','P54274','P54652','Q06609','Q13535','Q14565','Q6PIW4','Q8IZU3','Q8WVM7','Q99708','Q9BWT6','Q9BXU0','Q9NYB0','Q9P2W1','Q9UJ98','Q9UQE7' ];
MATCH (p1:Protein)-[r]-(p2:Protein)
WHERE p1.id IN $ids AND p2.id IN $ids AND id(p1) < id(p2)
RETURN p1, r, p2;

