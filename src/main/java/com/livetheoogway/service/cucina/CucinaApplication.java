package com.livetheoogway.service.cucina;

import com.livetheoogway.service.cucina.entity.Order;
import com.livetheoogway.service.cucina.resource.OrderResource;
import io.appform.dropwizard.sharding.DBShardingBundle;
import io.appform.dropwizard.sharding.config.ShardedHibernateFactory;
import io.appform.dropwizard.sharding.dao.LookupDao;
import io.dropwizard.Application;
import io.dropwizard.setup.Bootstrap;
import io.dropwizard.setup.Environment;

import java.util.List;

public class CucinaApplication extends Application<CucinaConfiguration> {

    private DBShardingBundle<CucinaConfiguration> dbShardingBundle;

    public static void main(final String[] args) throws Exception {
        new CucinaApplication().run(args);
    }

    @Override
    public String getName() {
        return "Cucina";
    }

    @Override
    public void initialize(final Bootstrap<CucinaConfiguration> bootstrap) {
        dbShardingBundle = new DBShardingBundle<CucinaConfiguration>(
                "cucina",
                List.of("com.livetheoogway.service.cucina.entity")
        ) {
            @Override
            protected ShardedHibernateFactory getConfig(final CucinaConfiguration configuration) {
                return configuration.getShards();
            }
        };
        bootstrap.addBundle(dbShardingBundle);
    }

    @Override
    public void run(final CucinaConfiguration configuration,
                    final Environment environment) {
        final LookupDao<Order> orderDao = dbShardingBundle.createParentObjectDao(Order.class);
        environment.jersey().register(new OrderResource(orderDao));
    }
}
