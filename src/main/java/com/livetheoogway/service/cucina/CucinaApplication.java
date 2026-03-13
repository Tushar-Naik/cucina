package com.livetheoogway.service.cucina;

import com.livetheoogway.service.cucina.db.InMemoryOrderDao;
import com.livetheoogway.service.cucina.resource.OrderResource;
import io.dropwizard.Application;
import io.dropwizard.setup.Bootstrap;
import io.dropwizard.setup.Environment;

public class CucinaApplication extends Application<CucinaConfiguration> {

    public static void main(final String[] args) throws Exception {
        new CucinaApplication().run(args);
    }

    @Override
    public String getName() {
        return "Cucina";
    }

    @Override
    public void initialize(final Bootstrap<CucinaConfiguration> bootstrap) {
    }

    @Override
    public void run(final CucinaConfiguration configuration,
                    final Environment environment) {
        final InMemoryOrderDao orderDao = new InMemoryOrderDao();
        environment.jersey().register(new OrderResource(orderDao));
    }
}
